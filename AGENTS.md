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
ansible-lint
```

To test the role without a server, put a stub `cinc-auditor` first in `PATH` that writes a JSON report to the `json:` reporter path and exits 100. To test it for real, run it against a Debian 13 VM. A Debian container with sshd also works, through a wrapper that runs `docker run cincproject/auditor`, but linux-baseline skips about 40 controls (sysctl, kernel modules, mounts) when it detects a container.

## Conventions

Conventional Commits (`git config core.hooksPath .githooks`). The repository is private for now and has no CI or release workflow.
