"""Impair the loopback path used by the LAN test, with 100 ms RTT and 2% loss."""

import heapq
import itertools
import random
import selectors
import socket
import time

LISTEN = ("127.0.0.2", 28721)
HOST = ("127.0.0.1", 28721)
ONE_WAY_SECONDS = 0.05
LOSS_RATE = 0.02


def main():
    random_source = random.Random(4204)
    sequence = itertools.count()
    pending = []
    routes = {}

    with selectors.DefaultSelector() as poll, socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as listener:
        listener.bind(LISTEN)
        poll.register(listener, selectors.EVENT_READ)
        print("LAN test proxy listening on %s:%d" % LISTEN, flush=True)

        while True:
            now = time.monotonic()
            while pending and pending[0][0] <= now:
                _, _, target, address, packet = heapq.heappop(pending)
                if address is None:
                    target.send(packet)
                else:
                    target.sendto(packet, address)

            timeout = max(0.0, pending[0][0] - now) if pending else None
            for event, _ in poll.select(timeout):
                try:
                    packet, address = event.fileobj.recvfrom(65535)
                except ConnectionResetError:
                    continue
                if random_source.random() < LOSS_RATE:
                    continue
                if event.fileobj is listener:
                    target = routes.get(address)
                    if target is None:
                        target = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                        target.connect(HOST)
                        routes[address] = target
                        poll.register(target, selectors.EVENT_READ, address)
                    destination = None
                else:
                    target, destination = listener, event.data
                deadline = time.monotonic() + ONE_WAY_SECONDS
                heapq.heappush(pending, (deadline, next(sequence), target, destination, packet))


if __name__ == "__main__":
    main()
