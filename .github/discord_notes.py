"""Turns one version's notes into the message the release workflow posts to Discord.

    python3 discord_notes.py <version> <notes.md> <link> < support note > payload.json

Each game's part gets a box with a color of its own (the page in the options window
uses the same three). Discord takes 4096 characters in a box and 6000 in a message.
"""
import json
import re
import sys

GAMES = {"Retail only": 0x7FB4E6, "Forever only": 0xE0B46A, "Both games": 0xC2B59E}
MAIN = 0xF5AA23
BOX, MESSAGE = 4000, 5900


def sections(text):
    """[(heading or None, [lines])], split at the "## " headings."""
    parts = [(None, [])]
    for line in text.splitlines():
        if line.startswith("## "):
            parts.append((line[3:].strip(), []))
        else:
            parts[-1][1].append(re.sub(r"^### (.*)", r"**\1**", line))
    return parts


def body(lines):
    return re.sub(r"\n{3,}", "\n\n", "\n".join(lines)).strip()


def payload(version, text, link, support):
    text = re.sub(r"\A\s*# [^\n]*\n", "", text)
    more = "[Full notes](%s)" % link
    main, end, games = [], [], []
    for heading, lines in sections(text):
        if heading in GAMES:
            games.append([heading, lines, False])
        else:
            where = end if games else main
            where += ([] if heading is None else ["", "**%s**" % heading]) + lines
    end += ["", support]
    if not games:  # notes that don't say their games: one box, as ever
        main, end = main + end[:-2], end[-2:]

    main_cut = False

    def shown(lines, cut):
        return body(lines + (["", more] if cut else []))

    def boxes():
        out = [{"title": "DaylightUI " + version, "url": link, "description": shown(main, main_cut), "color": MAIN}]
        out += [{"title": h, "description": shown(l, cut), "color": GAMES[h]} for h, l, cut in games]
        out.append({"description": body(end), "color": MAIN})
        return [b for b in out if b["description"]]

    def size(b):
        return len(b.get("title", "")) + len(b["description"])

    # Too long: first the thank-yous become names alone, so the notes stay whole.
    if sum(map(size, boxes())) > MESSAGE:
        names = list(dict.fromkeys(m for line in end for m in re.findall(r" by (\[[^\]]+\]\([^)]+\))", line)))
        if names:
            end = [line for line in end if not re.search(r" by \[[^\]]+\]\(", line)]
            at = end.index("**Thanks to**") + 1 if "**Thanks to**" in end else 0
            end[at:at] = [", ".join(names)]

    # Still too long: whole lines go from the end of the longest part, with a link to the rest.
    while True:
        out = boxes()
        if sum(map(size, out)) <= MESSAGE and all(size(b) <= BOX for b in out):
            return {"embeds": out}
        longest = max(games, key=lambda g: len(body(g[1])), default=None)
        if longest and len(body(longest[1])) > len(body(main)):
            longest[1].pop()
            longest[2] = True
        elif main:
            main.pop()
            main_cut = True
        else:
            end.pop(0)


if __name__ == "__main__":
    sys.stdin.reconfigure(encoding="utf-8")
    version, path, link = sys.argv[1:4]
    with open(path, encoding="utf-8") as f:
        print(json.dumps(payload(version, f.read(), link, sys.stdin.read().strip())))
