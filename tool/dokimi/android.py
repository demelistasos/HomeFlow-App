# Νέος χρήστης σε Android, με ψεύτικα στοιχεία
import sys, os, re, subprocess, time, html
os.makedirs('out', exist_ok=True)
APK, TAG = sys.argv[1:3]
PKG = 'com.demelistasos.homeflow'
def adb(*a, **k): return subprocess.run(['adb', *a], capture_output=True, **k).stdout
def sh(c): return adb('shell', c).decode('utf8', 'replace')
n = 0
def shot(name):
    global n; n += 1
    open(f'out/{TAG}-{n:02d}-{name}.png', 'wb').write(adb('exec-out', 'screencap', '-p'))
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

def has(t): return any(t in s for s, _ in nodes())
def field(): return [s.strip() for s, _ in nodes() if re.match(r'^[\d.,+ ]+$', s.strip())]
KEYS = {'1': (141, 1725), '2': (408, 1725), '5': (408, 1880), '0': (408, 2190), ',': (141, 2190)}
def openform():
    tap('Νέα κίνηση', at=(964, 2011)); tap('Νέο έξοδο', wait=5)
def close():
    for _ in range(4):
        if has('Ναι, κλείσιμο'): tap('Ναι, κλείσιμο', wait=3); return
        if not has('Αποθήκευση'): return
        sh('input keyevent 4'); time.sleep(5)
adb('uninstall', PKG); print(adb('install', APK))
start(); tap('Ξεκινάω' if has('Ξεκινάω') else 'Νέο αρχείο')
for _ in range(3): sh('input swipe 500 1800 500 500 300')
time.sleep(1); tap('Ξεκινάμε', wait=6)
if has('Allow'): tap('Allow', exact=True)
# 1. γράψιμο από το πληκτρολόγιο της οθόνης, ένα «πίσω»
openform()
if 'mInputShown=true' not in sh('dumpsys input_method'):
    print('το πληκτρολόγιο δεν άνοιξε μόνο του'); sh('input tap 400 530'); time.sleep(3)
for k in '12,50': sh('input tap %d %d' % KEYS[k]); time.sleep(.4)
shot('πληκτρα-αμεσως'); time.sleep(4); shot('πληκτρα-μετα'); print('A πεδίο:', field())
sh('input keyevent 4'); time.sleep(6); shot('ενα-πισω'); print('A ένα πίσω, ερώτηση κλεισίματος:', has('Να κλείσει χωρίς'), 'πληκτρολόγιο:', 'mInputShown=true' in sh('dumpsys input_method'))
if has('Να κλείσει χωρίς'): tap('Όχι', wait=3)
tap('Σούπερ'); tap('Αποθήκευση', last=True, wait=4); shot('αποθηκευτηκε'); print('A σώθηκε:', has('12,50'))
sh(f'am force-stop {PKG}'); start(); shot('ξανα-ανοιγμα')
ok = has('12,50'); print('σώθηκε μετά το κλείσιμο:', ok, flush=True)
# 2. πλήκτρα εξωτερικού πληκτρολογίου, γρήγορα και αργά
openform(); sh('input text 12,50'); time.sleep(6); print('B γρήγορα:', field()); shot('εξωτ-γρηγορα'); close()
openform()
for k in ('8', '9', 'COMMA', '12', '7'): sh('input keyevent ' + k); time.sleep(1)
time.sleep(3); print('C αργά (12,50):', field()); shot('εξωτ-αργα'); close()
# 3. βοήθεια, λογαριασμοί
tap('Περισσότερα'); shot('περισσοτερα'); tap('Βοήθεια'); shot('βοηθεια'); sh('input keyevent 4'); time.sleep(2)
tap('Λογαριασμοί'); shot('λογαριασμοι')
open(f'out/{TAG}-log.txt', 'w').write(sh('logcat -d -s flutter:V AndroidRuntime:E | tail -60'))
if not ok: raise SystemExit(1)
