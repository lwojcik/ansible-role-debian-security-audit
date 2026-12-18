#!/bin/sh
# Audits a Debian 13 container with the role in docker mode, checks the results and that the
# audit wrote nothing on the container. Needs Docker, and ansible-playbook and ssh-keygen here.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
# Under the repository, so that Docker Desktop and Rancher Desktop can mount it into the auditor.
work="$root/.ansible/tests"
target=security-audit-test-target

rm -rf "$work"
mkdir -p "$work/roles"
ln -s "$root" "$work/roles/lwojcik.debian_security_audit"
ssh-keygen -q -t ed25519 -N "" -C security-audit-test -f "$work/key"
cp "$work/key.pub" "$root/tests/target/key.pub"
trap 'docker rm --force "$target" >/dev/null 2>&1 || true; rm -f "$root/tests/target/key.pub"' EXIT

docker build --quiet --tag "$target" "$root/tests/target"
docker rm --force "$target" >/dev/null 2>&1 || true
docker run --detach --name "$target" "$target"
address=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$target")

# Files changed after this marker were written during the audit.
sleep 1
docker exec "$target" touch /tmp/before-audit

cat > "$work/hosts.yml" <<HOSTS
all:
  hosts:
    target:
      ansible_host: $address
      ansible_user: admin
      ansible_port: 22
      ansible_ssh_private_key_file: $work/key
HOSTS

# With JUNIT_OUTPUT_DIR set, write the "Assert ..." tasks as JUnit test results.
if [ -n "${JUNIT_OUTPUT_DIR:-}" ]; then
    mkdir -p "$JUNIT_OUTPUT_DIR"
    JUNIT_OUTPUT_DIR=$(cd "$JUNIT_OUTPUT_DIR" && pwd)
    export JUNIT_OUTPUT_DIR
    export ANSIBLE_CALLBACKS_ENABLED=ansible.builtin.junit
    export JUNIT_TEST_CASE_PREFIX=Assert
fi

ANSIBLE_ROLES_PATH="$work/roles" ANSIBLE_HOST_KEY_CHECKING=false \
    ansible-playbook -i "$work/hosts.yml" "$root/tests/test.yml" \
    -e "test_report_dir=$work/reports" -e "test_target=$target"
