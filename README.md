# lwojcik.debian_security_audit

A read-only security audit of Debian servers. It reports which hardening practices are missing or misconfigured.

The role writes no checks of its own. It runs the [DevSec Hardening Framework](https://dev-sec.io/) baselines, [linux-baseline](https://github.com/dev-sec/linux-baseline) and [ssh-baseline](https://github.com/dev-sec/ssh-baseline), with [Cinc Auditor](https://cinc.sh/start/auditor/), the free build of InSpec.

ssh-baseline reads only `/etc/ssh/sshd_config`. On Debian, where settings live in `sshd_config.d/` drop-ins or are left at sshd's defaults, that file alone reports secure servers as insecure. The role therefore runs ssh-baseline through a small adapter profile that hands it the settings sshd actually uses, as printed by `sshd -T`. The controls and their expected values stay DevSec's.

Supported: Debian 13 (trixie), ansible-core 2.21 or newer.

## Read-only

Every task runs on the machine that runs the playbook. From there, Cinc Auditor connects to the server over SSH and runs commands that read state (`stat`, `cat`, `sysctl`, `dpkg-query` and similar). Nothing is installed, uploaded or written on the server. The only traces left are the ones any SSH login leaves: the auth log, the journal, `wtmp` and `/run/motd.dynamic`.

The audit runs under `--check` too, since it changes nothing.

## What it checks

- **linux-baseline:** kernel and network sysctl settings, permissions of `/etc/passwd`, `/etc/shadow`, cron and home directories, SUID/SGID binaries, insecure packages (telnet, rsh, NIS…), PAM and password policy, `login.defs`, mount options, core dumps, auditd.
- **ssh-baseline:** the sshd configuration, covering ciphers, key exchange and MACs, root login, password authentication, forwarding, timeouts, logging, and the permissions of the configuration files. The SSH client checks (`ssh_config`) are off by default.

The DevSec baselines are strict. On a stock Debian 13 server, about 20 controls fail, such as `LoginGraceTime` above 30s or TCP forwarding allowed. Each one is a real difference from their policy. Fix it, or waive it with a reason.

Each control and its rationale are in the profile repositories. The HTML report links every finding to its control.

## Requirements

Cinc Auditor on the machine that runs the playbook. `security_audit_auditor` says how the role gets it:

| Mode | What it does | Needs |
|---|---|---|
| `docker` (default) | Runs the auditor in Docker, from an image the role builds on the first run. Nothing is installed | Docker running |
| `local` | Uses the auditor already installed, `security_audit_binary` | Cinc Auditor installed |
| `install` | Like `local`, but first installs the auditor with Cinc's install script when it is missing, and adds curve25519 support | sudo and a C compiler on that machine; the role asks for the password |

`docker` and `install` use the version in `security_audit_cinc_version`. To install it yourself for `local`:

```sh
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-auditor
```

The auditor downloads the profiles when it runs, so that machine also needs internet access. `inspec` also works in `local` mode: set `security_audit_binary: inspec` and add the licence flag to `security_audit_extra_args`.

Cinc Auditor's SSH library can use curve25519 key exchange only with the optional `x25519` Ruby gem, which Cinc does not ship. Without it, servers that allow only modern key exchanges (curve25519, sntrup761, ML-KEM), as hardened servers often do, cannot be reached: the run stops with `could not settle on kex algorithm`. So `docker` mode builds its own image from the official one with that gem (`files/docker/Dockerfile`, a minute or two on the first run), and `install` mode adds the gem to the installed auditor. In `local` mode the role warns when the gem is missing; add it with `sudo env MAKE="make MAKEDIRS='mkdir -p'" /opt/cinc-auditor/embedded/bin/gem install x25519`, which needs a C compiler. (The `MAKEDIRS` setting is needed on macOS, where Cinc's build expects Homebrew's `gmkdir`.)

In `docker` mode the container sees only the report directory, the role's working directory, the SSH key and its `.pub` file, each at the same path as on the host. It runs as your user.

The auditor cannot ask for an SSH key's passphrase. A key with a passphrase works only through your SSH agent, and the role checks this before it starts:

- `local` and `install` use the agent directly. The role stops if the agent does not hold the key: add it with `ssh-add`. On macOS, `UseKeychain yes` and `AddKeysToAgent yes` in `~/.ssh/config` add it at the first `ssh` login.
- `docker` can reach the agent on Linux, and on macOS only with Docker Desktop. With Rancher Desktop, Colima or OrbStack on macOS, use `install` or `local` for a key with a passphrase.

The SSH login has to work without a prompt (a key, or the SSH agent), and the user needs sudo on the server.

## Use

```yaml
- name: Audit server security
  hosts: all
  gather_facts: false
  roles:
    - role: lwojcik.debian_security_audit
```

`playbooks/audit.yml` is that playbook. The connection comes from the usual inventory variables: `ansible_host`, `ansible_user`, `ansible_port`, and `ansible_ssh_private_key_file` or `ansible_private_key_file`. The sudo password comes from `ansible_become_password` when it is set. Ansible does not show a password given with `-K` to roles, so `playbooks/audit.yml` asks for it; press Enter when sudo needs none. An inventory you already use works unchanged:

```sh
ansible-galaxy role install git+file:///path/to/ansible-role-debian-security-audit,main,lwojcik.debian_security_audit
ansible-playbook -i ~/workspace/vps-config/inventory/hosts.yml playbooks/audit.yml
```

Add `--ask-vault-pass` or `--vault-password-file` when the inventory has vaulted variables.

The run lists the findings grouped by area, with what DevSec expects and what the server has:

```text
SSH server (2)
  sshd-19  Specify Limit for maximum authentication retries: expected 2, found 3
  sshd-21  Specify maximum startups: expected 10:30:60, found 10:30:100
```

Then the play fails with one line giving the number of findings; set `security_audit_fail_on_findings: false` to finish without failing. The reports go to `reports/<host>-<time>` next to the playbook:

- `.md`: the same groups, with each check's explanation. The easiest to read
- `.html`: every check, passed or not, from Cinc Auditor
- `.json`: the raw results

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_linux_baseline` | linux-baseline 2.11.0 | linux-baseline release to run |
| `security_audit_ssh_baseline` | ssh-baseline 2.8.1 | ssh-baseline release to run, against `sshd -T` |
| `security_audit_ssh_client_checks` | `false` | Also check the SSH client configuration (controls ssh-01 to ssh-22) |
| `security_audit_extra_profiles` | `[]` | More profiles: URLs, paths, or anything `cinc-auditor exec` accepts |
| `security_audit_auditor` | `docker` | How to run the auditor: `docker`, `local` or `install` (see Requirements) |
| `security_audit_cinc_version` | `7.3.4` | Cinc Auditor version for `docker` and `install` |
| `security_audit_docker_build` | `true` | Build the `docker` mode image with curve25519 support. When `false`, `security_audit_docker_image` is downloaded as it is |
| `security_audit_docker_base_image` | `cincproject/auditor:<version>` | Image the build starts from |
| `security_audit_docker_image` | `cinc-auditor-x25519:<version>` | Image for `docker` mode. To rebuild it, remove it with `docker image rm` |
| `security_audit_embedded_ruby` | `/opt/cinc-auditor/embedded/bin/ruby` | Ruby of the installed auditor, for `local` and `install` |
| `security_audit_x25519_version` | `1.0.11` | x25519 gem version that `install` adds |
| `security_audit_binary` | `cinc-auditor` | Auditor command or path for `local` and `install` |
| `security_audit_controller_sudo_password` | empty | sudo password on the machine that runs the playbook, for `install`. When empty and sudo needs one, the role asks |
| `security_audit_inputs` | `{}` | Settings for the DevSec profiles (InSpec inputs). `sshd_custom_port` comes from `ansible_port` |
| `security_audit_extra_args` | `[]` | Extra arguments for `exec` |
| `security_audit_sudo` | `true` | Run the checks with sudo. Without it, root-only files cannot be read and their checks fail |
| `security_audit_sudo_password` | `ansible_become_password`, or empty | Sudo password, when sudo needs one |
| `security_audit_waivers` | `{}` | Accepted findings, see below |
| `security_audit_report_dir` | `{{ playbook_dir }}/reports` | Where the reports go |
| `security_audit_fail_on_findings` | `true` | Fail the play on findings. When `false`, they are shown as a warning |
| `security_audit_min_impact` | `0.0` | Report only failed controls with at least this impact (0.0 to 1.0) |

## Waivers

Some findings are deliberate, for example IP forwarding on a Docker host. Waive them by control id, with the reason:

```yaml
security_audit_waivers:
  sysctl-01:
    justification: Docker needs IPv4 forwarding
  os-10:
    justification: Waiting for the next kernel upgrade
    expiration_date: 2027-03-31
```

A waived control does not run and is not reported as a finding. The summary counts the waived checks and lists their ids, and the Markdown report lists them with their reasons and end dates, so they are not forgotten. After its `expiration_date`, a control runs again.

Waivers work for the SSH controls too.

Profile settings, such as the allowed SSH ciphers (`sshd_valid_ciphers`, `sshd_valid_kexs`, `sshd_valid_macs`) or the files that must not have SUID or SGID set (`blacklist`), are InSpec inputs. Set them in `security_audit_inputs`:

```yaml
security_audit_inputs:
  sshd_valid_kexs: mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256
```

The role sets `sshd_custom_port` from `ansible_port`, so a server on another port than 22 passes the port check.

## Licence

MIT
