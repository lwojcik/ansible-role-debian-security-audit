# Working in this repository

This is the Ansible role `lwojcik.debian_security_audit`. It supports Debian 13 (trixie) targets and ansible-core 2.21 or newer. [README.md](README.md) describes how to use it.

The role must never change the server. Every task is delegated to localhost with `become: false`, and the server is reached only by the auditor. Do not add tasks that run on the target, and do not install anything on it. Only the `install` mode installs software, and only on the controller (`tasks/install.yml`).

The checks come from the DevSec InSpec profiles pinned in `defaults/main.yml`. Fix a false positive with an input or a documented waiver, not with checks of our own.

The one exception is `files/ssh-effective/libraries/sshd_effective_config.rb`. It replaces InSpec's `sshd_config` resource with the output of `sshd -T`, so that ssh-baseline sees drop-ins and defaults. It also maps the two values that `sshd -T` prints differently (`LoginGraceTime` in seconds, and `ChallengeResponseAuthentication` under its new name). The adapter profile around it is rendered from `templates/ssh-effective/` into a temporary directory on the controller.

`templates/findings.j2` turns the JSON report into findings; `templates/summary.j2` (console) and `templates/report.md.j2` (Markdown report) present them.

Variable names are the public interface. Treat renaming or removing one as a breaking change.

## Checks

```sh
pip install -r requirements-test.txt
```

| Command | Checks | Needs |
|---|---|---|
| `ansible-lint` | Ansible and YAML | |
| `shellcheck --shell=sh .githooks/commit-msg tests/*.sh` | Shell scripts | |
| `tests/run.sh` | Audits a Debian 13 container (`tests/target/`) in docker mode, with a sudo password and only modern key exchanges. Checks that findings fail the play, that the SSH checks see drop-ins and the port, that waivers and expired waivers work, that the three reports are written, and that nothing was written on the container | Docker, `ssh-keygen` |

linux-baseline skips about 40 controls (sysctl, kernel modules, mounts) in a container, so `tests/run.sh` tests the role, not the profiles. `local` and `install` modes are not tested in CI; try them by hand.

## Conventions and releases

Conventional Commits (`git config core.hooksPath .githooks`), tests in AppVeyor, releases through the Release workflow, which uses [lwojcik/github-action-ansible-galaxy-release](https://github.com/lwojcik/github-action-ansible-galaxy-release) and has a dry run option. The version is the git tag; do not tag or edit `CHANGELOG.md` by hand. The workflow needs the secrets `GALAXY_API_KEY` and `RELEASE_TOKEN`.
