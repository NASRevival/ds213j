#!/usr/bin/python3
"""Send only a WoL packet on the configured LAN. No PBS credentials required."""
import os
import socket
import time

mac = bytes.fromhex(os.environ["NAS_MAC"].replace(":", ""))
if len(mac) != 6:
    raise ValueError("Invalid NAS MAC")
packet = b"\xff" * 6 + mac * 16
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sender:
    sender.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
    for attempt in range(3):
        sender.sendto(packet, (os.environ["LAN_BROADCAST"], 9))
        time.sleep(1)
