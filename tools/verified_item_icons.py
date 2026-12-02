"""Approved inventory PNGs are native masters. Legacy exporters leave them in place."""
import json
from pathlib import Path

VERIFIED_ICONS = json.loads(Path(__file__).with_suffix(".json").read_text())
