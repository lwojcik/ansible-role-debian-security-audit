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

Cinc Auditor installed on the machine that runs the playbook:

```sh
curl -L https://omnitruck.cinc.sh/install.sh | sudo bash -s -- -P cinc-auditor
```

This works on macOS and Linux. On macOS, the `.dmg` from <https://downloads.cinc.sh/files/stable/cinc-auditor/> works too.

The auditor downloads the profiles when it runs, so that machine also needs internet access. `inspec` also works: set `security_audit_binary: inspec` and add the licence flag to `security_audit_extra_args`.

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

When there are findings, the play fails with a list of them, most severe first:

```text
[1.0] sysctl-01: IPv4 Forwarding
    Kernel Parameter net.ipv4.ip_forward value is expected to eq 0
```

Full reports go to `reports/<host>-<time>.html` and `.json` next to the playbook.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `security_audit_linux_baseline` | linux-baseline 2.11.0 | linux-baseline release to run |
| `security_audit_ssh_baseline` | ssh-baseline 2.8.1 | ssh-baseline release to run, against `sshd -T` |
| `security_audit_ssh_client_checks` | `false` | Also check the SSH client configuration (controls ssh-01 to ssh-22) |
| `security_audit_extra_profiles` | `[]` | More profiles: URLs, paths, or anything `cinc-auditor exec` accepts |
| `security_audit_binary` | `cinc-auditor` | Auditor command or path |
| `security_audit_extra_args` | `[]` | Extra arguments for `exec`, such as `--input-file inputs.yml` |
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

A waived control does not run and is not reported. After its `expiration_date`, it runs again.

Waivers work for the SSH controls too.

Profile settings, such as the allowed SSH ciphers (`sshd_valid_ciphers`, `sshd_valid_kexs`, `sshd_valid_macs`) or which SUID binaries are expected, are InSpec inputs. Set them in a file and pass `--input-file` in `security_audit_extra_args`.

## Licence

MIT
