# The server the tests audit: Debian 13 with sshd, an admin user whose sudo needs a password,
# and only the modern key exchanges that hardened servers often allow, as on a real server.
FROM debian:trixie-slim
RUN apt-get update \
    && apt-get install --yes --no-install-recommends openssh-server sudo \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --shell /bin/bash admin \
    && echo 'admin:audit' | chpasswd \
    && echo 'admin ALL=(ALL) ALL' > /etc/sudoers.d/admin \
    && chmod 440 /etc/sudoers.d/admin \
    && printf 'KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512,curve25519-sha256\nPasswordAuthentication no\n' \
        > /etc/ssh/sshd_config.d/test.conf \
    && mkdir -p /run/sshd /home/admin/.ssh
COPY key.pub /home/admin/.ssh/authorized_keys
RUN chown -R admin:admin /home/admin/.ssh \
    && chmod 700 /home/admin/.ssh \
    && chmod 600 /home/admin/.ssh/authorized_keys
CMD ["/usr/sbin/sshd", "-D", "-e"]
