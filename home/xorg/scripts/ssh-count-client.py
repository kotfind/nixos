import json
from dataclasses import asdict, dataclass
from pathlib import Path

import zmq
from click import Path as ClickPath
from click import command, option


@dataclass(frozen=True)
class Options:
    """Client options."""

    icon: str
    """Icon shown before the connection counts."""

    crit: str
    """Colour used when there is at least one authenticated connection."""

    warn: str
    """Colour used when there are only unauthenticated connections."""

    socket_path: Path
    """Path to the daemon's Unix socket."""

    timeout: float
    """Seconds to wait for an update before showing disconnection."""


@dataclass(frozen=True)
class Msg:
    """SSH connection count message."""

    authed: int
    """Number of authenticated connections."""

    total: int
    """Total number of established connections."""

    @classmethod
    def from_json(cls, data: str) -> "Msg":
        """Deserialize a message from JSON."""

        return cls(**json.loads(data))

    def to_json(self) -> str:
        """Serialize the message to JSON."""

        return json.dumps(asdict(self))


def format_label(msg: Msg, options: Options) -> str:
    """Format an SSH count message as a polybar label."""

    text = f"{options.icon} {msg.authed}/{msg.total}"

    if msg.authed > 0:
        return f"%{{F{options.crit}}}{text}%{{F-}}"
    if msg.total > 0:
        return f"%{{F{options.warn}}}{text}%{{F-}}"
    return text


def stream(options: Options) -> None:
    """Print labels as updates arrive from the daemon."""

    context = zmq.Context()
    subscriber = context.socket(zmq.SUB)
    subscriber.setsockopt(zmq.SUBSCRIBE, b"")
    subscriber.connect(f"ipc://{options.socket_path}")

    poller = zmq.Poller()
    poller.register(subscriber, zmq.POLLIN)

    disconnected = False
    timeout_ms = int(options.timeout * 1000)

    try:
        while True:
            if poller.poll(timeout_ms):
                msg = Msg.from_json(subscriber.recv_string())
                print(format_label(msg, options), flush=True)
                disconnected = False
            elif not disconnected:
                print(f"{options.icon} ?", flush=True)
                disconnected = True
    finally:
        subscriber.close(linger=0)
        context.term()


@command()
@option(
    "--icon",
    required=True,
    help="Icon shown before the connection counts.",
)
@option(
    "--crit",
    required=True,
    help="Colour used when there is at least one authenticated connection.",
)
@option(
    "--warn",
    required=True,
    help="Colour used when there are only unauthenticated connections.",
)
@option(
    "--socket",
    "socket_path",
    required=True,
    type=ClickPath(path_type=Path),
    help="Path to the daemon's Unix socket.",
)
@option(
    "--timeout",
    required=True,
    type=float,
    help="Seconds to wait for an update before showing disconnection.",
)
def main(
    icon: str,
    crit: str,
    warn: str,
    socket_path: Path,
    timeout: float,
) -> None:
    """Run the polybar SSH count client."""

    options = Options(
        icon=icon,
        crit=crit,
        warn=warn,
        socket_path=socket_path,
        timeout=timeout,
    )
    stream(options)


if __name__ == "__main__":
    main()
