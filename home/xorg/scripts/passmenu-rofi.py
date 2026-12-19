import os
from pathlib import Path
from subprocess import DEVNULL, PIPE, run

from click import UNPROCESSED, argument, command, option


def store_dir() -> Path:
    """Return the password-store directory."""

    raw = os.environ.get("PASSWORD_STORE_DIR")
    return Path(raw).expanduser() if raw else Path.home() / ".password-store"


def list_entries(root: Path) -> list[str]:
    """Return the entry names under `root`, without the `.gpg` suffix."""

    entries: list[str] = []
    for path in root.rglob("*.gpg"):
        entries.append(str(path.relative_to(root).with_suffix("")))
    return sorted(entries)


def pick(entries: list[str], rofi_args: list[str]) -> str:
    """Return the entry selected in rofi, or an empty string if cancelled."""

    result = run(
        ["rofi", "-dmenu", *rofi_args],
        input="\n".join(entries),
        text=True,
        stdout=PIPE,
    )
    return result.stdout.rstrip("\n")


def copy_password(name: str) -> None:
    run(["pass", "show", "-c", name], stderr=DEVNULL)


def type_password(name: str) -> None:
    shown = run(
        ["pass", "show", name],
        text=True,
        stdout=PIPE,
    )
    first_line = shown.stdout.split("\n", 1)[0]
    run(
        ["xdotool", "type", "--clearmodifiers", "--file", "-"],
        input=first_line,
        text=True,
    )


@command(context_settings={"ignore_unknown_options": True})
@option(
    "--type",
    "typeit",
    is_flag=True,
    help="Type the password instead of copying it to the clipboard.",
)
@argument("rofi_args", nargs=-1, type=UNPROCESSED)
def main(typeit: bool, rofi_args: tuple[str, ...]) -> None:
    """Pick a password-store entry with rofi and copy or type it."""

    entries = list_entries(store_dir())
    if not entries:
        return

    name = pick(entries, list(rofi_args))
    if not name:
        return

    if typeit:
        type_password(name)
    else:
        copy_password(name)


if __name__ == "__main__":
    main()
