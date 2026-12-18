#!/usr/bin/env python3
"""Write a one-item Sparkle appcast."""
import argparse
import email.utils
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)


def build_appcast(version, build, min_system, url, length, signature, notes_url, pub_date=None):
    s = lambda name: f"{{{SPARKLE}}}{name}"  # noqa: E731
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "Project Manager"
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"Version {version}"
    ET.SubElement(item, "pubDate").text = pub_date or email.utils.formatdate(usegmt=True)
    ET.SubElement(item, s("version")).text = build
    ET.SubElement(item, s("shortVersionString")).text = version
    ET.SubElement(item, s("minimumSystemVersion")).text = min_system
    ET.SubElement(item, s("releaseNotesLink")).text = notes_url
    ET.SubElement(
        item,
        "enclosure",
        {
            "url": url,
            "length": str(length),
            "type": "application/octet-stream",
            s("edSignature"): signature,
        },
    )
    ET.indent(rss)
    return ET.ElementTree(rss)


def main():
    p = argparse.ArgumentParser()
    for name in ("version", "build", "min-system", "url", "length", "signature", "release-notes-url", "out"):
        p.add_argument(f"--{name}", required=True)
    a = p.parse_args()
    build_appcast(
        a.version, a.build, a.min_system, a.url, a.length, a.signature, a.release_notes_url
    ).write(a.out, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    main()
