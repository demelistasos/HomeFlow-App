# Νέος χρήστης σε Android, με ψεύτικα στοιχεία
import os, re, subprocess, time, html
os.makedirs('out', exist_ok=True)
PKG = 'com.demelistasos.homeflow'
def adb(*a, **k): return subprocess.run(['adb', *a], capture_output=True, **k).stdout
def sh(c): return adb('shell', c).decode('utf8', 'replace')
n = 0
def shot(name):
    global n; n += 1
    open(f'out/{n:02d}-{name}.png', 'wb').write(adb('exec-out', 'screencap', '-p'))
def nodes():
    sh('uiautomator dump /sdcard/u.xml'); x = sh('cat /sdcard/u.xml')
    r = []
    for m in re.finditer(r'<node ([^>]*)>', x):
        g = dict(re.findall(r'([\w-]+)="([^"]*)"', m[1])); b = list(map(int, re.findall(r'\d+', g['bounds'])))
        r.append((html.unescape(g.get('text', '') + ' ' + g.get('content-desc', '')), b))
    return r
def tap(t, last=False, wait=2, at=None, exact=False):
    for _ in range(5):
        f = [b for s, b in nodes() if (t == s.strip() if exact else t in s)]
        if f:
            b = f[-1 if last else 0]; sh(f'input tap {(b[0]+b[2])//2} {(b[1]+b[3])//2}'); time.sleep(wait); return
        time.sleep(1)
    print('Δεν βρέθηκε:', t, [s for s, _ in nodes() if s.strip()], flush=True); shot('δεν-βρέθηκε')
    if at: sh('input tap %d %d' % at); time.sleep(wait)
def start(): sh(f'monkey -p {PKG} -c android.intent.category.LAUNCHER 1'); time.sleep(14)
print(adb('install', 'build/app/outputs/flutter-apk/app-release.apk'))
start(); shot('ανοιγμα')
if any('Allow' in s for s, _ in nodes()): tap('Allow', exact=True)
tap('Ξεκινάω'); shot('ενοτητες')
for _ in range(3): sh('input swipe 500 1800 500 500 300')
time.sleep(1); tap('Ξεκινάμε', wait=4); shot('αρχικη')
if any('Allow' in s for s, _ in nodes()): tap('Allow', exact=True); shot('μετα-την-αδεια')
tap('Νέα κίνηση', at=(964, 2011)); shot('πλην-συν'); tap('Νέο έξοδο'); sh('input text 12,50'); time.sleep(1); shot('ποσο')
sh('input keyevent 4'); time.sleep(1); shot('χωρις-πληκτρολογιο')
tap('Σούπερ'); tap('Αποθήκευση', last=True, wait=3); shot('αποθηκευτηκε')
tap('Περισσότερα'); shot('περισσοτερα'); tap('Βοήθεια'); shot('βοηθεια'); sh('input keyevent 4'); time.sleep(1)
tap('Λογαριασμοί'); shot('λογαριασμοι')
sh(f'am force-stop {PKG}'); start(); shot('ξανα-ανοιγμα')
ok = any('12,50' in s for s, _ in nodes()); print('σώθηκε μετά το κλείσιμο:', ok)
open('out/result.txt', 'w').write(f'saved={ok}\n' + sh(f'logcat -d -s flutter AndroidRuntime | tail -40'))
if not ok: raise SystemExit(1)
