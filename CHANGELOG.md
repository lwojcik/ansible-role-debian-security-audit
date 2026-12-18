# Changelog

## 0.1.0

### Features

- Read-only Debian security audit with the DevSec baselines
- Run the auditor from Docker by default, or install it
- Group the findings, show expected and found values, and write a Markdown report
- Count and list waived checks in the summary and the report

### Fixes

- Ask for the sudo password, since roles cannot see a -K password
- Keep the sudo password in a private file and show why an audit failed
- Reach servers that allow only modern key exchanges
- Use the SSH agent for keys with a passphrase, and explain when it cannot
- Pass the admin password to sudo on the controller, which become could not
- Build curve25519 support on macOS, where Cinc expects Homebrew's gmkdir
- Keep sudo's prompt out of the checks and pass the SSH port to ssh-baseline

### Documentation

- Shorten the README and lead with what the role does and how to run it

