# lwojcik.debian_security_audit

[![Build status](https://ci.appveyor.com/api/projects/status/github/lwojcik/ansible-role-debian-security-audit?branch=main&svg=true)](https://ci.appveyor.com/project/lwojcik/ansible-role-debian-security-audit/branch/main)

Checks a Debian server against common hardening practices and tells you what is missing or misconfigured. **It never changes the server.**

```text
2 finding(s) on web1, 1 waived. Full report: /home/me/infra/reports/web1-20261218T153848Z.md

SSH server (2)
  sshd-19  Specify Limit for maximum authentication retries: expected 2, found 3
  sshd-21  Specify maximum startups: expected 10:30:60, found 10:30:100

Waived (1): sysctl-01. Reasons are in the report.
```

Supported and tested: Debian 13 (trixie) servers, ansible-core 2.21 or newer.

## What it does

1. Runs [Cinc Auditor](https://cinc.sh/start/auditor/) (free InSpec) on your machine, where you run `ansible-playbook`.
2. It reads the server's settings over SSH. Nothing is installed or written there.
3. It compares them with the [DevSec](https://dev-sec.io/) [Linux](https://github.com/dev-sec/linux-baseline) and [SSH](https://github.com/dev-sec/ssh-baseline) baselines.
4. It prints a summary and saves full reports to `reports/` next to your playbook.

### What gets checked

| Area | Examples |
|---|---|
| SSH server | ciphers, key exchange, MACs, root login, password logins, forwarding, timeouts |
| Kernel and network | sysctl settings, core dumps |
| Files | permissions of `/etc/passwd`, `/etc/shadow`, cron and home directories, SUID/SGID binaries, mount options |
| Packages | insecure ones such as telnet, rsh and NIS |
| Logins | PAM, password policy, `login.defs`, auditd |

The baselines are strict: a stock Debian 13 server fails about 20 checks. Fix each finding, or [waive it](#ignoring-a-finding) with a reason.

## Quick start

You need:

- an SSH login to the server that works without a prompt (a key, or a key in your SSH agent)
- sudo on the server
- Docker running on your machine, or see [Without Docker](#without-docker)

**1. Install the role.** In `requirements.yml`:

```yaml
roles:
  - name: lwojcik.debian_security_audit
    version: v0.1.0
```

Then `ansible-galaxy install -r requirements.yml`.

**2. Write a playbook** (or use [playbooks/audit.yml](playbooks/audit.yml), which also accepts `ansible_become_password` from the inventory)

```yaml
- name: Audit server security
  hosts: all
  gather_facts: false
  vars_prompt:
    - name: audit_sudo_password
      prompt: Sudo password on the servers (Enter if none is needed)
      private: true
      default: ""
  roles:
    - role: lwojcik.debian_security_audit
      vars:
        security_audit_sudo_password: "{{ audit_sudo_password }}"
```

The playbook asks for the sudo password itself because Ansible doesn't show a password given with `-K` to roles.

**3. Run it** with the inventory you already use

```sh
ansible-playbook -i inventory.yml audit.yml
```

The connection comes from the usual inventory variables (`ansible_host`, `ansible_user`, `ansible_port`, `ansible_ssh_private_key_file`). Add `--ask-vault-pass` if the inventory is vaulted.

The first run takes a few minutes longer, because it builds the Docker image.

## Reading the results

The console shows one line per finding, grouped by area. The play then fails if there were findings. To finish without failing, set `security_audit_fail_on_findings: false`.

The reports are in `reports/<host>-<time>` next to the playbook:

| File | What's in it |
|---|---|
| `.md` | **Start here.** The findings, each with an explanation of why it matters, and the waived checks |
| `.html` | Every check, passed or not |
| `.json` | The raw results |

## Ignoring a finding

If a finding is deliberate, waive it by its id and give the reason:

```yaml
security_audit_waivers:
  sysctl-01:
    justification: Docker needs IPv4 forwarding
  os-10:
    justification: Waiting for the next kernel upgrade
    expiration_date: 2027-03-31   # the check runs again after this date
```

Waived checks are not run. They are still counted in the summary and listed with their reasons in the `.md` report, so they don't get forgotten.

To change what a check expects instead of skipping it, set the profile's inputs:

```yaml
security_audit_inputs:
  sshd_valid_kexs: mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256
```

Other useful inputs are `sshd_valid_ciphers`, `sshd_valid_macs`, and `blacklist`, the files that must not be SUID or SGID. The SSH port check uses `ansible_port`, so you don't need to set it.

## Without Docker

`security_audit_auditor` sets how Cinc Auditor runs:

| Value | What happens | Use it when |
|---|---|---|
| `docker` (default) | Runs in a container. Nothing is installed on your machine | Docker is running |
| `install` | Installs Cinc Auditor on your machine on the first run, then reuses it | You have no Docker, or your SSH key has a passphrase (see below). Needs sudo and a C compiler; the role asks for the password |
| `local` | Uses a Cinc Auditor you installed yourself | You manage it yourself |

To install it yourself for `local`:

```sh
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-auditor
sudo env MAKE="make MAKEDIRS='mkdir -p'" /opt/cinc-auditor/embedded/bin/gem install x25519
```

The second command adds curve25519 support. For why, see [Troubleshooting](#troubleshooting).

## Troubleshooting

**`could not settle on kex algorithm`**
The server allows only modern key exchanges. Cinc Auditor needs the `x25519` Ruby gem for them, and it doesn't ship with it.
- `docker` and `install` modes add the gem themselves.
- In `local` mode, install it with the command above. It needs a C compiler. The `MAKEDIRS` part is for macOS.

**The role stops because your SSH key has a passphrase**
Cinc Auditor can't ask for a passphrase, so the key must be in your SSH agent.
- Add it with `ssh-add`. On macOS, `UseKeychain yes` and `AddKeysToAgent yes` in `~/.ssh/config` add it when you first log in with `ssh`.
- On macOS, `docker` mode can reach the agent only with Docker Desktop. With Rancher Desktop, Colima or OrbStack, use `install` or `local`.

**Root-only files show up as failures**
The checks need sudo on the server. Keep `security_audit_sudo: true`, and give the sudo password if sudo needs one.

**SSH findings even though the settings are fine**
They shouldn't happen. ssh-baseline only reads `/etc/ssh/sshd_config`, so the role gives it the settings sshd actually uses, from `sshd -T`, which includes drop-ins and defaults. If you still see one, check `sudo sshd -T` on the server.

## Variables

**What to check**

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_waivers` | `{}` | Findings to ignore, [see above](#ignoring-a-finding) |
| `security_audit_inputs` | `{}` | Settings for the DevSec profiles |
| `security_audit_min_impact` | `0.0` | Report only findings with at least this impact (0.0 to 1.0) |
| `security_audit_ssh_client_checks` | `false` | Also check the SSH client configuration (ssh-01 to ssh-22) |
| `security_audit_extra_profiles` | `[]` | More InSpec profiles: URLs or paths |
| `security_audit_linux_baseline` | linux-baseline 2.11.0 | linux-baseline release |
| `security_audit_ssh_baseline` | ssh-baseline 2.8.1 | ssh-baseline release |

**Results**

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_report_dir` | `{{ playbook_dir }}/reports` | Where the reports go |
| `security_audit_fail_on_findings` | `true` | Fail the play when there are findings. When `false`, they are shown as a warning |

**On the server**

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_sudo` | `true` | Run the checks with sudo |
| `security_audit_sudo_password` | `ansible_become_password`, or empty | The sudo password, when sudo needs one |

**Running Cinc Auditor**

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_auditor` | `docker` | `docker`, `install` or `local`, [see above](#without-docker) |
| `security_audit_cinc_version` | `7.3.4` | Version for `docker` and `install` |
| `security_audit_binary` | `cinc-auditor` | Command for `local` and `install`. `inspec` also works, with its licence flag in `security_audit_extra_args` |
| `security_audit_extra_args` | `[]` | Extra arguments for `cinc-auditor exec` |
| `security_audit_controller_sudo_password` | empty | sudo password on your machine, for `install`. The role asks when it's needed |
| `security_audit_docker_build` | `true` | Build the image with curve25519 support. When `false`, `security_audit_docker_image` is pulled as it is |
| `security_audit_docker_base_image` | `cincproject/auditor:<version>` | Image the build starts from |
| `security_audit_docker_image` | `cinc-auditor-x25519:<version>` | Image for `docker` mode. Remove it with `docker image rm` to rebuild it |
| `security_audit_embedded_ruby` | `/opt/cinc-auditor/embedded/bin/ruby` | Cinc's Ruby, for `local` and `install` |
| `security_audit_x25519_version` | `1.0.11` | x25519 gem version for `install` |

In `docker` mode, the container runs as your user. It sees only the report directory, the role's working directory and your SSH key.

## Licence

MIT
