"""Reject local build paths in the executable, including non-printable sections."""
from pathlib import Path
import sys

binary = Path(sys.argv[1]).read_bytes()
markers = (bytes(Path.home()), b"/Users/", b"/var/folders/", b"/private/tmp/")
if any(marker in binary for marker in markers if len(marker) > 1):
    sys.exit("Local build path found in executable. Refusing to package it.")
