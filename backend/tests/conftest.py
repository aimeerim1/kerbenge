import os
import sys
import tempfile
from pathlib import Path

# main.py builds a default app on import; keep its files out of the repo.
_tmp = tempfile.mkdtemp()
os.environ.setdefault("SAFECROWD_DB", os.path.join(_tmp, "default.db"))
os.environ.setdefault("SAFECROWD_PHOTOS", os.path.join(_tmp, "photos"))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
