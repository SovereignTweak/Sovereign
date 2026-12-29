#!/usr/bin/env python3
"""Put Sovereign into your own copy of TikTok.

  python3 inject.py TikTok.ipa [out.ipa]

Keep this file next to the two others from the release: the .deb and SovereignMind.dylib.
TikTok.ipa has to be decrypted. The first run downloads cyan, the tool that does the injecting,
into a folder next to this file. Works on a Mac, on Linux and in WSL on Windows.
The result is fakesigned: TrollStore takes it as it is, SideStore and the others sign it again."""
import glob, os, shutil, subprocess, sys, tempfile, zipfile
HERE = os.path.dirname(os.path.abspath(__file__))
CYAN = 'https://github.com/asdfzxcvbn/pyzule-rw/archive/main.zip'


def find(pattern):
    """The newest one next to this file, in the current folder, or where a build puts it."""
    got = [p for d in (HERE, os.getcwd(), os.path.join(HERE, '..', 'packages')) for p in glob.glob(os.path.join(d, pattern))]
    return max(got, key=os.path.getmtime) if got else None


def cyan():
    """cyan, if you have it. Otherwise a copy of its own, so that nothing else on your computer changes."""
    if shutil.which('cyan'): return 'cyan'
    env = os.path.join(HERE, '.cyan'); own = os.path.join(env, 'bin', 'cyan')
    if not os.path.exists(own):
        print('Getting cyan (only the first time)...', flush=True)
        try:
            subprocess.run([sys.executable, '-m', 'venv', '--clear', env], check=True)
            subprocess.run([os.path.join(env, 'bin', 'pip'), 'install', '-q', '--disable-pip-version-check', CYAN], check=True)
        except (OSError, subprocess.CalledProcessError): sys.exit('Could not get cyan. On Debian and Ubuntu, "sudo apt install python3-venv" often helps.')
    return own


def main():
    a = sys.argv[1:]
    if not 1 <= len(a) <= 2 or a[0].startswith('-'): sys.exit(__doc__)
    if os.name == 'nt': sys.exit("This doesn't work on Windows itself. Install WSL (run: wsl --install), then try again in there.")
    tiktok = os.path.abspath(a[0]); out = os.path.abspath(a[1] if len(a) > 1 else 'TikTok-Sovereign.ipa')
    if not os.path.isfile(tiktok): sys.exit("Can't find " + tiktok)
    if not zipfile.is_zipfile(tiktok): sys.exit("That isn't an IPA: " + tiktok)
    if tiktok == out: sys.exit('Give the new file another name than the old one.')
    deb, mind = find('*overeign*.deb'), find('SovereignMind.dylib')
    if not deb: sys.exit("Can't find Sovereign's .deb. Put it next to inject.py.")
    subprocess.run([cyan(), '-i', tiktok, '-o', out, '-f', deb, '-s', '-c', '1', '--overwrite'], check=True)
    if mind:
        # Next to Sovereign, which loads it the first time it is asked something.
        with zipfile.ZipFile(out) as z: names = [n for n in z.namelist() if n.endswith('/Frameworks/Sovereign.dylib')]
        if not names: sys.exit('cyan did not put Sovereign in.')
        with tempfile.TemporaryDirectory() as d:
            copy = shutil.copy(mind, d)
            if shutil.which('ldid'): subprocess.run(['ldid', '-S', copy], check=True)
            info = zipfile.ZipInfo(os.path.dirname(names[0]) + '/SovereignMind.dylib', (2026, 1, 1, 0, 0, 0)); info.external_attr = 0o100755 << 16; info.create_system = 3
            with zipfile.ZipFile(out, 'a') as z: z.writestr(info, open(copy, 'rb').read(), zipfile.ZIP_DEFLATED, 1)
    else: print("SovereignMind.dylib isn't here, so Get to the point and Translate won't show up.")
    print('\nDone. Install this with SideStore, LiveContainer or whatever you use:\n' + out)


if __name__ == '__main__': main()
