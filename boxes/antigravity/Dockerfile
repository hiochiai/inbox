FROM debian:13-slim

# Install necessary runtime, user setup, and Antigravity CLI
RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    curl \
    git \
    gnupg \
    lsb-release \
    openssh-client \
    gosu \
    sudo \
    coreutils \
    ca-certificates \
    && curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null \
    && apt-get update && apt-get install -y --no-install-recommends \
    docker-ce-cli \
    docker-compose-plugin \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd inbox \
    && useradd -m -g inbox -d /home/inbox inbox \
    && curl -fsSL https://antigravity.google/cli/install.sh | bash \
    && install /root/.local/bin/agy /usr/local/bin/agy \
    && rm -rf /root/.local/bin/agy /root/.cache/antigravity \
    && mkdir -p /workspace

# Create entrypoint script
COPY --chmod=755 boxes/antigravity/entrypoint.sh /usr/local/bin/entrypoint.sh

LABEL io.github.hiochiai.inbox.ask="1" io.github.hiochiai.inbox.agent="antigravity"
COPY --chmod=755 runtime/inbox-ask /usr/local/bin/inbox-ask
COPY --chmod=755 runtime/ask-child /usr/local/lib/inbox/ask-child
COPY skills/inbox-runtime/SKILL.md /usr/local/share/inbox/skills/inbox-runtime/SKILL.md

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

