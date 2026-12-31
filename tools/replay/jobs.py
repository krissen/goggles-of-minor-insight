"""--jobs for run.py and record.py: a run waits rather than computes, so many go at once."""
import argparse
from concurrent.futures import ThreadPoolExecutor


def count(text):
    number = int(text)
    if number < 1:
        raise argparse.ArgumentTypeError("at least 1")
    return number


def add_argument(parser, default):
    parser.add_argument("--jobs", type=count, default=default, help=f"how many to play at once, {default} unless given")


def in_order(work, items, jobs):
    """work(item) for each, at most jobs at once, yielded in the order of items. With 1 job, one at a time as asked for."""
    if jobs == 1:
        yield from map(work, items)
        return
    with ThreadPoolExecutor(jobs) as pool:
        yield from pool.map(work, items)
