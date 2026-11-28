## Ask another agent from an InBox session

1. On the host, sign in to the child profile. For a Codex reviewer, run:

   ```bash
   inbox codex -p reviewer --sign-in-with-chatgpt
   ```

2. From the project directory, start the parent with access to your Docker daemon:

   ```bash
   inbox claude -p work -D /var/run/docker.sock --
   ```

   Adjust the socket path for your installation. Docker access gives the parent control over the daemon. See [Docker setup](../../docs/docker_outside_of_docker.md).

3. Ask the parent, “Have the Codex reviewer profile review my changes.” The bundled `inbox-runtime` skill explains how to send the request. The equivalent command inside the parent is:

   ```bash
   printf '%s\n' 'Review the current changes and report regressions.' | inbox-ask codex -p reviewer
   ```

The child reads the same project at the same working directory. It can write to its own profile. Only the task on stdin is passed from the conversation. Send another request to start a new child. Open `inbox-ask --help` inside the parent for supported agents and launch settings. See [where files persist](../../skills/inbox-runtime/SKILL.md#choose-where-to-save-a-file) before choosing where to save an answer.

If an older custom parent or child image lacks the helper, update its profile Dockerfile to a base image containing `inbox-ask`. Rebuild the image on the host and start a new parent session. For the parent profile in this example, run:

```bash
inbox profile build-image claude work
```
