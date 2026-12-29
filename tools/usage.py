"""-h and --help for the tools without argparse: usage.check(__doc__, ...) ends the run before anything is read or written."""
import sys


def check(doc, *known):
    """Prints doc and exits 0 on -h or --help, and 2 on an argument that starts with "-" and is not in known."""
    if {"-h", "--help"} & set(sys.argv[1:]):
        print(doc)
        sys.exit(0)
    for argument in sys.argv[1:]:
        if argument.startswith("-") and argument not in known:
            print(f"unknown argument {argument}\n\n{doc}", file=sys.stderr)
            sys.exit(2)
