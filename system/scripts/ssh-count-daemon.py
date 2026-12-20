import json
import os
import pwd
import time
from dataclasses import asdict, dataclass
from pathlib import Path

import psutil
import zmq
from click import FloatRange
from click import Path as ClickPath
from click import command, option


@dataclass(frozen=True)
class Msg:
    """SSH connection count message."""

    authed: int
    total: int

    @classmethod
    def from_json(cls, data: str) -> "Msg":
        """Deserialize a message from JSON."""

        return cls(**json.loads(data))

    def to_json(self) -> str:
        """Serialize the message to JSON."""

        return json.dumps(asdict(self))


def _excluded_uids() -> set[int]:
    """Return uids of unauthenticated sshd processes."""

    try:
        return {pwd.getpwnam("sshd").pw_uid}
    except KeyError:
        return set()


def _process_uid(pid: int) -> int | None:
    """Return the effective uid of a process, or None if unavailable."""

    try:
        return psutil.Process(pid).uids().effective
    except (psutil.NoSuchProcess, psutil.AccessDenied):
        return None


def count_connections(ports: set[int]) -> Msg:
    """Return the current SSH connection counts."""

    excluded = _excluded_uids()
    authed = 0
    total = 0

    for conn in psutil.net_connections(kind="tcp"):
        if conn.status != psutil.CONN_ESTABLISHED:
            continue
        if not conn.laddr or conn.laddr.port not in ports:
            continue

        total += 1
        if conn.pid is None:
            continue
        uid = _process_uid(conn.pid)
        if uid is not None and uid not in excluded:
            authed += 1

    return Msg(authed=authed, total=total)


def _serve(socket_path: Path, ports: set[int], interval: float) -> None:
    """Publish connection counts over a ZeroMQ IPC socket."""

    socket_path.parent.mkdir(parents=True, exist_ok=True)
    socket_path.unlink(missing_ok=True)

    context = zmq.Context()
    publisher = context.socket(zmq.PUB)
    publisher.bind(f"ipc://{socket_path}")
    os.chmod(socket_path, 0o666)

    next_poll = time.monotonic()

    try:
        while True:
            publisher.send_string(count_connections(ports).to_json())

            next_poll += interval
            delay = next_poll - time.monotonic()
            if delay > 0:
                time.sleep(delay)
            else:
                next_poll = time.monotonic()
    finally:
        publisher.close(linger=0)
        context.term()
        socket_path.unlink(missing_ok=True)


@command()
@option(
    "--socket",
    "socket_path",
    required=True,
    type=ClickPath(path_type=Path),
    help="Path to the Unix socket to listen on.",
)
@option(
    "--port",
    "ports",
    required=True,
    type=int,
    multiple=True,
    help="SSH port to count connections on. Repeatable.",
)
@option(
    "--interval",
    required=True,
    type=FloatRange(min=0, min_open=True),
    help="Seconds to wait between connection count polls.",
)
def main(
    socket_path: Path,
    ports: tuple[int, ...],
    interval: float,
) -> None:
    """Run the SSH count daemon."""

    try:
        _serve(socket_path, set(ports), interval)
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
