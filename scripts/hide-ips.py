#!/usr/bin/env python3
"""Hides the platform's IP addresses in Terraform output before it is printed (logs and PR comments are public).

Reads the current state as JSON on stdin (`terraform show -json`), collects every single IP address in it
(server IPv4/IPv6, tunnel origin IPs), prints a GitHub `::add-mask::` line for each, and replaces them in the
given files with "[ip hidden]". Networks such as 0.0.0.0/0 stay readable.

Usage: terraform show -json | python3 -I scripts/hide-ips.py plan.txt [more files...]
"""
import ipaddress
import json
import sys


def strings(node):
    if isinstance(node, dict):
        for value in node.values():
            yield from strings(value)
    elif isinstance(node, list):
        for value in node:
            yield from strings(value)
    elif isinstance(node, str):
        yield node


def single_ip(text):
    """The address part if text is one host address (optionally with a full-length prefix), else None."""
    try:
        iface = ipaddress.ip_interface(text)
    except ValueError:
        return None
    if iface.network.prefixlen != iface.max_prefixlen:  # a network, e.g. 0.0.0.0/0
        return None
    if iface.ip.is_unspecified or iface.ip.is_loopback:
        return None
    return text.split("/")[0]


def main():
    raw = sys.stdin.read().strip()
    state = json.loads(raw) if raw else {}
    ips = sorted({ip for s in strings(state) if (ip := single_ip(s))}, key=len, reverse=True)
    for ip in ips:
        print(f"::add-mask::{ip}")
    for path in sys.argv[1:]:
        with open(path, encoding="utf-8") as f:
            text = f.read()
        for ip in ips:
            text = text.replace(ip, "[ip hidden]")
        with open(path, "w", encoding="utf-8") as f:
            f.write(text)
    print(f"Hidden {len(ips)} IP address(es) from the state.", file=sys.stderr)


if __name__ == "__main__":
    main()
