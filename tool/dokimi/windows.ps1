# Νέος χρήστης σε Windows, με ψεύτικα στοιχεία. Μόνο πληκτρολόγιο, εικόνα μετά από κάθε βήμα.
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory out -Force | Out-Null
$rel = 'build/windows/x64/runner/Release'
Get-ChildItem $rel -Name | Tee-Object out/files.txt
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public class W { [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h,int c); [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h); [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte sc, uint f, UIntPtr x); [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint c, uint t); }
'@
function Shot($n) { $b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i=New-Object System.Drawing.Bitmap $b.Width,$b.Height; [System.Drawing.Graphics]::FromImage($i).CopyFromScreen(0,0,0,0,$i.Size); $i.Save("$PWD/out/$n.png") }
function Keys($k,$s=1) { [System.Windows.Forms.SendKeys]::SendWait($k); Start-Sleep $s }
function Key($vk,$up) { [W]::keybd_event($vk, [byte][W]::MapVirtualKey($vk,0), $(if($up){2}else{0}), [UIntPtr]::Zero); Start-Sleep -Milliseconds 80 }
function Ctrl($ch) { $v=[byte][char]$ch; Key 0x11 $false; Key $v $false; Key $v $true; Key 0x11 $true; Start-Sleep 2 }
function Open { $p = Start-Process "$rel/HomeFlow.exe" -PassThru; Start-Sleep 14; $p.Refresh(); [W]::ShowWindow($p.MainWindowHandle,3)|Out-Null; [W]::SetForegroundWindow($p.MainWindowHandle)|Out-Null; Start-Sleep 2; $p }
# όπως σε νέο υπολογιστή: πακέτο μέσα από zip, σε φάκελο με ελληνικά και κενά
$app = "$env:USERPROFILE\Desktop\Δοκιμή χρήστη"
Compress-Archive "$rel/*" out.zip; Expand-Archive out.zip $app; Remove-Item out.zip; $rel = $app
$p = Open; Shot 1-welcome
$p.Modules | Where-Object ModuleName -match 'msvcp|vcruntime' | ForEach-Object FileName | Tee-Object out/runtime.txt
Keys '{TAB}' ; Keys '{ENTER}' 2; Shot 2-sections
1..10 | ForEach-Object { Keys '{TAB}' 0 }; Start-Sleep 1; Keys '{ENTER}' 3; Shot 3-home
Ctrl 'E'; Keys '12,50'; Keys '{TAB}'; Keys ' '; Shot 4-expense
Keys '+{TAB}'; Keys '{ENTER}' 3; Shot 5-saved
Get-ChildItem "$env:USERPROFILE\Documents" -Recurse -Name | Tee-Object out/data.txt
$p.CloseMainWindow() | Out-Null; Start-Sleep 3
$p = Open; Shot 6-reopened
Keys '{F1}' 2; Shot 7-help; Keys '{ESC}'; Ctrl '0'; Shot 8-settings
if ($p.HasExited) { throw 'Η εφαρμογή έκλεισε μόνη της' }
$f = "$env:USERPROFILE\Documents\NIKOnomy\homeflow-data.json"
$d = Get-Content $f -Raw -Encoding utf8 | ConvertFrom-Json
"κινήσεις: $($d.transactions.Count), ποσό: $($d.transactions[0].amount)" | Tee-Object out/result.txt
if ($d.transactions.Count -ne 1) { throw 'Δεν αποθηκεύτηκε η κίνηση' }
