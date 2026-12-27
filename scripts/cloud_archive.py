"""Prepare the locally signed standard bundle for Xcode's cloud signing workflow."""
from datetime import datetime, timezone
from pathlib import Path
import plistlib
import re
import subprocess
import sys

root = Path(sys.argv[1])
archive = root / "Tiny Voice.xcarchive"
app = archive / "Products/Applications/Tiny Voice.app"
app.parent.mkdir(parents=True)
subprocess.run(["ditto", ".build/package-development/Tiny Voice.app", app], check=True)
subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
signature = subprocess.check_output(["codesign", "-dvv", app], stderr=subprocess.STDOUT).decode()
team = re.search(r"^TeamIdentifier=(\w{10})$", signature, re.MULTILINE)
identity = re.search(r"^Authority=(Apple Development: .*)$", signature, re.MULTILINE)
if not team or not identity:
    sys.exit("Archive the Apple Development build with a valid team identity.")
props = {k: info[k] for k in ("CFBundleIdentifier", "CFBundleVersion", "CFBundleShortVersionString")}
props.update(ApplicationPath="Applications/Tiny Voice.app", Architectures=["arm64"],
             SigningIdentity=identity[1], Team=team[1])
metadata = dict(ApplicationProperties=props, ArchiveVersion=2, Name="Tiny Voice",
                CreationDate=datetime.now(timezone.utc).replace(tzinfo=None), SchemeName="Tiny Voice")
(archive / "Info.plist").write_bytes(plistlib.dumps(metadata))
options = dict(method="developer-id", destination="upload", signingStyle="automatic", teamID=team[1])
(root / "upload.plist").write_bytes(plistlib.dumps(options))
