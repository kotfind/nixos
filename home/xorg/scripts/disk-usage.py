import math
from dataclasses import dataclass
from pathlib import Path

import psutil
from click import command, option


@dataclass(frozen=True, order=True)
class Mount:
    """Mounted filesystem candidate on a disk."""

    is_root: bool
    total: int
    mountpoint: str


def parent_disk(device: str) -> str:
    """Return the name of the physical disk a device belongs to."""

    name = Path(device).resolve().name
    sys_path = Path(f"/sys/class/block/{name}").resolve()
    parent = sys_path.parent
    return parent.name if parent.name != "block" else sys_path.name


def find_mountpoints() -> list[str]:
    """Return the main mounted filesystem of each connected disk."""

    drives: dict[str, list[Mount]] = {}
    for partition in psutil.disk_partitions(all=False):
        try:
            total = psutil.disk_usage(partition.mountpoint).total
        except OSError:
            continue

        mount = Mount(
            is_root=partition.mountpoint == "/",
            total=total,
            mountpoint=partition.mountpoint,
        )
        drives.setdefault(parent_disk(partition.device), []).append(mount)

    return [max(entries).mountpoint for entries in drives.values()]


def usage_percent(mountpoint: str) -> int:
    """Return the used percentage of a filesystem."""

    usage = psutil.disk_usage(mountpoint)
    total = usage.used + usage.free
    if total == 0:
        return 0
    return math.ceil(usage.used * 100 / total)


def format_drive(
    percent: int,
    icon: str,
    warn_percent: int,
    crit_percent: int,
    warn_color: str,
    crit_color: str,
) -> str:
    """Format one drive's usage as a polybar label."""

    text = f"{icon}{percent:3d}%"
    if percent >= crit_percent:
        return f"%{{F{crit_color}}}{text}%{{F-}}"
    if percent >= warn_percent:
        return f"%{{F{warn_color}}}{text}%{{F-}}"
    return text


@command()
@option("--icon", required=True, help="Icon shown before each percentage.")
@option("--warn-color", required=True, help="Colour used for warning usage.")
@option("--crit-color", required=True, help="Colour used for critical usage.")
@option(
    "--warn-percent",
    type=int,
    default=80,
    show_default=True,
    help="Usage percentage at which a drive turns yellow.",
)
@option(
    "--crit-percent",
    type=int,
    default=90,
    show_default=True,
    help="Usage percentage at which a drive turns red.",
)
def main(
    icon: str,
    warn_color: str,
    crit_color: str,
    warn_percent: int,
    crit_percent: int,
) -> None:
    """Print the disk usage of every connected drive for polybar."""

    labels = [
        format_drive(
            usage_percent(mountpoint),
            icon,
            warn_percent,
            crit_percent,
            warn_color,
            crit_color,
        )
        for mountpoint in find_mountpoints()
    ]
    print(" ".join(labels))


if __name__ == "__main__":
    main()
