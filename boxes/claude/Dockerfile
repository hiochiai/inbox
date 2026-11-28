FROM node:24-alpine

ARG CLAUDE_CODE_VERSION=latest

RUN apk add --no-cache \
    bash \
    curl \
    docker-cli \
    docker-cli-compose \
    git \
    openssh-client \
    shadow \
    gosu \
    sudo \
    coreutils \
    && npm install -g @anthropic-ai/claude-code@${CLAUDE_CODE_VERSION} \
    && npm cache clean --force \
    && usermod -l inbox node \
    && usermod -d /home/inbox -m inbox \
    && groupmod -n inbox node \
    && mkdir -p /workspace

# Create entrypoint script
COPY --chmod=755 boxes/claude/entrypoint.sh /usr/local/bin/entrypoint.sh

LABEL io.github.hiochiai.inbox.ask="1" io.github.hiochiai.inbox.agent="claude"
COPY --chmod=755 runtime/inbox-ask /usr/local/bin/inbox-ask
COPY --chmod=755 runtime/ask-child /usr/local/lib/inbox/ask-child
COPY skills/inbox-runtime/SKILL.md /etc/claude-code/.claude/skills/inbox-runtime/SKILL.md

WORKDIR /workspace

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]

