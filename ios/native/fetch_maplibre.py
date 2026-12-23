"""Fetch the official static device library, pinned to the upstream release digest."""
import hashlib
import shutil
import tempfile
from pathlib import Path
from urllib.request import urlopen
from zipfile import ZipFile

DEST = Path(__file__).resolve().parent.parent / 'build' / 'MapLibre.xcframework' / 'ios-arm64'
URL = 'https://github.com/maplibre/maplibre-native/releases/download/ios-v7.1.0/MapLibre.static.xcframework.zip'
DIGEST = '713c2aceb526eb9570f70d1b06399610dcaf07e91e76ded9bb99c23d2b52a0fb'

def fetch():
    DEST.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryFile() as stream, urlopen(URL,timeout=180) as response:
        h=hashlib.sha256()
        for chunk in iter(lambda: response.read(1<<20),b''):
            stream.write(chunk)
            h.update(chunk)
        if h.hexdigest()!=DIGEST:
            raise ValueError('MapLibre archive digest mismatch')
        stream.seek(0)
        with ZipFile(stream) as z:
            for file in z.namelist():
                if file.startswith('MapLibre.xcframework/ios-arm64/MapLibre.framework/') and '..' not in Path(file).parts:
                    z.extract(file,DEST.parent.parent)
if __name__=='__main__':
    fetch()
