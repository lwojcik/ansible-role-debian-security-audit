# Cinc Auditor with curve25519 key exchange. Its SSH library, net-ssh, needs the optional
# x25519 gem for that, which the official image lacks. Servers that allow only modern key
# exchanges (curve25519, sntrup761, ML-KEM) cannot be reached without it.
ARG CINC_IMAGE=cincproject/auditor:7.3.4

FROM ${CINC_IMAGE} AS build
ARG X25519_VERSION=1.0.11
RUN apt-get update \
 && apt-get install -y --no-install-recommends build-essential \
 && /opt/cinc-auditor/embedded/bin/gem install --no-document x25519 -v "${X25519_VERSION}"

FROM ${CINC_IMAGE}
COPY --from=build /opt/cinc-auditor/embedded/lib/ruby/gems/ /opt/cinc-auditor/embedded/lib/ruby/gems/
RUN /opt/cinc-auditor/embedded/bin/ruby -e 'require "net/ssh"; require "net/ssh/transport/algorithms"; \
      abort "curve25519 support did not load" unless Net::SSH::Transport::Kex::Curve25519Sha256Loader::LOADED'
