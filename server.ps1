# Cove - local helper for the launcher UI. Keep this file ASCII-only (Windows PowerShell 5.1 reads it as ANSI).
# It only listens on localhost, and every API call needs the per-session token baked into the page.
param([int]$Port = 47615, [switch]$NoBrowser, [switch]$Bg)
$ErrorActionPreference = 'Stop'
$App = $PSScriptRoot
# Windows 11 hands every console program to Windows Terminal, which shows it even when asked to hide.
# conhost --headless gives PowerShell a console that is never drawn, so the helper always runs that way.
function Start-Helper([string]$extra) {
  $ps = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $App 'server.ps1') + '" -Bg' + $extra
  try { Start-Process 'conhost.exe' ('--headless powershell.exe ' + $ps) -WindowStyle Hidden } catch { Start-Process 'powershell.exe' ('-WindowStyle Hidden ' + $ps) -WindowStyle Hidden }
}
if (-not $Bg) { if ($NoBrowser) { Start-Helper ' -NoBrowser' } else { Start-Helper '' }; exit }   # started in a visible console (old shortcut, by hand): restart unseen and close it
$Data = Join-Path $App 'data'
$Url = "http://localhost:$Port/"
$Token = [guid]::NewGuid().ToString('N')
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Open-UI {
  if ($NoBrowser) { return }
  # the autoplay switch lets menu sounds play for controller-only use (browsers otherwise wait for a key press or click)
  try { Start-Process 'msedge.exe' "--app=$Url --autoplay-policy=no-user-gesture-required" } catch { Start-Process $Url }
}

# Window control: find Cove's own window, minimise/hide/restore it, and bring a game to the front.
try {
  Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential, Pack = 4)] public struct CovePK { public Guid f; public uint p; }
[StructLayout(LayoutKind.Explicit, Size = 24)] public struct CovePV { [FieldOffset(0)] public ushort vt; [FieldOffset(8)] public IntPtr p; }
[ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface ICoveProps { int GetCount(out uint c); int GetAt(uint i, out CovePK k); int GetValue(ref CovePK k, out CovePV v); int SetValue(ref CovePK k, ref CovePV v); int Commit(); }
[ComImport, Guid("00021401-0000-0000-C000-000000000046")] public class CoveShellLink {}
public static class CoveWin {
  // Stamps a shortcut with Cove's taskbar ID, so the shortcut, a pin made from it and Cove's window are all one taskbar button
  public static void LinkId(string lnk, string id) {
    object o = new CoveShellLink();
    System.Runtime.InteropServices.ComTypes.IPersistFile pf = (System.Runtime.InteropServices.ComTypes.IPersistFile)o; pf.Load(lnk, 2);
    ICoveProps ps = (ICoveProps)o;
    CovePK k = new CovePK(); k.f = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"); k.p = 5;
    CovePV v = new CovePV(); v.vt = 31; v.p = Marshal.StringToCoTaskMemUni(id);
    ps.SetValue(ref k, ref v); Marshal.FreeCoTaskMem(v.p); ps.Commit(); pf.Save(lnk, true); Marshal.ReleaseComObject(o);
  }
  [DllImport("shell32.dll")] static extern int SHGetPropertyStoreForWindow(IntPtr h, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out ICoveProps ps);
  // Gives Cove's window its own taskbar identity, so pinning it pins Cove (its name, icon and how to start it) and not Edge
  public static void Tag(IntPtr h, string id, string cmd, string icon, string name) {
    Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"); ICoveProps ps;
    if (SHGetPropertyStoreForWindow(h, ref iid, out ps) != 0) return;
    Guid fmt = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
    string[] vals = { cmd, icon, name, id }; uint[] pids = { 2, 3, 4, 5 };   // relaunch command, icon, display name, then the ID itself
    for (int i = 0; i < 4; i++) {
      CovePK k = new CovePK(); k.f = fmt; k.p = pids[i];
      CovePV v = new CovePV(); v.vt = 31; v.p = Marshal.StringToCoTaskMemUni(vals[i]);
      ps.SetValue(ref k, ref v); Marshal.FreeCoTaskMem(v.p);
    }
    ps.Commit(); Marshal.ReleaseComObject(ps);
  }
  delegate bool EnumProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public static void Close(IntPtr h) { PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero); }
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
  [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  // Cove's window is an Edge app window whose title starts with "Cove". The Claude app, Discord and others use the same window class,
  // and a normal Edge window can show a page called Cove, so the program and the rest of the title are checked too
  static bool Ours(IntPtr h, string title) {
    if (title.Contains(" - Microsoft")) return false;
    uint pid; GetWindowThreadProcessId(h, out pid);
    try { return String.Equals(System.Diagnostics.Process.GetProcessById((int)pid).ProcessName, "msedge", StringComparison.OrdinalIgnoreCase); } catch { return false; }
  }
  // Versions before 1.6 could mistake another app's window (Claude, with a chat called Cove) for this one and give it Cove's identity.
  // Takes that identity off every window that is not Cove's
  public static void Untag(string id) {
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      try {
        StringBuilder t = new StringBuilder(256), c = new StringBuilder(256);
        GetClassName(h, c, 256); if (!c.ToString().StartsWith("Chrome_WidgetWin")) return true;
        GetWindowText(h, t, 256); if (t.ToString().StartsWith("Cove") && Ours(h, t.ToString())) return true;
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"); ICoveProps ps;
        if (SHGetPropertyStoreForWindow(h, ref iid, out ps) != 0) return true;
        CovePK k = new CovePK(); k.f = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"); k.p = 5; CovePV v;
        if (ps.GetValue(ref k, out v) == 0 && v.vt == 31 && v.p != IntPtr.Zero) {
          bool mine = Marshal.PtrToStringUni(v.p) == id; Marshal.FreeCoTaskMem(v.p);
          if (mine) { foreach (uint pid in new uint[] { 2, 3, 4, 5 }) { k.p = pid; CovePV none = new CovePV(); ps.SetValue(ref k, ref none); } ps.Commit(); }
        }
        Marshal.ReleaseComObject(ps);
      } catch {}
      return true;
    }, IntPtr.Zero);
  }
  public static IntPtr Find() { return Find(false); }
  public static IntPtr Find(bool hidden) {   // hidden: also a window put away in the system tray
    IntPtr found = IntPtr.Zero;
    EnumWindows(delegate(IntPtr h, IntPtr l) {
      if (!hidden && !IsWindowVisible(h)) return true;
      StringBuilder t = new StringBuilder(256), c = new StringBuilder(256);
      GetWindowText(h, t, 256); GetClassName(h, c, 256);
      if (t.ToString().StartsWith("Cove") && c.ToString().StartsWith("Chrome_WidgetWin") && Ours(h, t.ToString())) { found = h; return false; }
      return true;
    }, IntPtr.Zero);
    return found;
  }
  // Windows only lets the active program hand focus to another window; a tap of Alt makes it allow this
  public static void Front(IntPtr h) {
    if (!IsWindowVisible(h)) ShowWindow(h, 5);
    if (IsIconic(h)) ShowWindow(h, 9);
    keybd_event(0x12, 0, 0, UIntPtr.Zero); keybd_event(0x12, 0, 2, UIntPtr.Zero);
    SetForegroundWindow(h);
  }
}
'@
  $HasWin = $true
} catch { $HasWin = $false }

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($Url)
$started = $false
$tries = 1; if ($NoBrowser) { $tries = 20 }          # after an update the old copy needs a moment to let go of the port
for ($i = 0; $i -lt $tries -and -not $started; $i++) {
  try { $listener.Start(); $started = $true } catch {
    if ($i + 1 -lt $tries) { Start-Sleep -Milliseconds 400; $listener = New-Object System.Net.HttpListener; $listener.Prefixes.Add($Url) }
  }
}
if (-not $started -and -not $NoBrowser) {   # a copy is already running; if it has stopped answering, replace it
  $alive = $false
  try { $q = [Net.WebRequest]::Create($Url + 'cove.ico'); $q.Timeout = 5000; $q.GetResponse().Close(); $alive = $true } catch [Net.WebException] { if ($_.Exception.Response) { $alive = $true } } catch {}
  if (-not $alive) {
    try { Stop-Process -Id ([int][IO.File]::ReadAllText((Join-Path $Data 'helper.pid'))) -Force -ErrorAction Stop; Start-Sleep -Milliseconds 800 } catch {}
    $listener = New-Object System.Net.HttpListener; $listener.Prefixes.Add($Url)
    try { $listener.Start(); $started = $true } catch {}
  }
}
if (-not $started) {   # already running and answering: bring its window forward, or open one if it was closed
  $h = [IntPtr]::Zero; if ($HasWin) { $h = [CoveWin]::Find($true) }
  if ($h -ne [IntPtr]::Zero) { [CoveWin]::Front($h) } else { Open-UI }
  exit
}
try { [void](New-Item -ItemType Directory -Force -Path $Data); [IO.File]::WriteAllText((Join-Path $Data 'helper.pid'), [string]$PID) } catch {}
Open-UI
$vbs = Join-Path $App 'Cove.vbs'   # copies updated from older versions get the hidden starter, and their shortcuts are switched to it
if (-not (Test-Path -LiteralPath $vbs) -or [IO.File]::ReadAllText($vbs) -notmatch 'headless') { try { [IO.File]::WriteAllText($vbs, ('Set s = CreateObject("WScript.Shell")' + "`r`n" + 'd = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)' + "`r`n" + 's.Run "conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File " & Chr(34) & d & "\server.ps1" & Chr(34) & " -Bg", 0, False' + "`r`n")) } catch {} }

# version.json says which version this is and which GitHub repo updates come from
$VerPath = Join-Path $App 'version.json'
$AppFiles = 'index.html', 'server.ps1', 'Cove.bat', 'Cove.vbs', 'cove.ico', 'README.txt', 'version.json'
$restart = $false
# The page installs this so that, if the helper is not running, the window shows Cove's own reconnect screen instead of Edge's error page
$SwJs = @'
const PAGE=`<!doctype html><html><head><meta charset="utf-8"><title>Cove</title><style>
html{height:100%;background:#050605;color:#fff;font:15px "Segoe UI",system-ui,sans-serif}body{margin:0;height:100%;display:grid;place-items:center;text-align:center}
h1{font-size:46px;font-weight:900;margin:0 0 6px;letter-spacing:-.02em}p{margin:0 0 26px;color:rgba(255,255,255,.62)}
a{display:inline-block;padding:13px 26px;border-radius:14px;background:#CCFF00;color:#0a0a0a;font-weight:700;text-decoration:none}
i{display:block;width:26px;height:26px;margin:22px auto 0;border-radius:50%;border:3px solid rgba(255,255,255,.15);border-top-color:#CCFF00;animation:s 1s linear infinite}@keyframes s{to{transform:rotate(1turn)}}
</style></head><body><div><h1>Cove</h1><p>Cove's helper is not running.</p><a href="cove://open">Start Cove</a><i></i></div>
<script>setInterval(()=>fetch('/cove.ico',{cache:'no-store'}).then(r=>r.ok&&location.reload(),()=>{}),1500)</script></body></html>`;
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',e=>e.waitUntil(self.clients.claim()));
self.addEventListener('fetch',e=>{if(e.request.mode==='navigate')e.respondWith(fetch(e.request).catch(()=>new Response(PAGE,{headers:{'Content-Type':'text/html'}})))});
'@
function Get-Ver { try { return [IO.File]::ReadAllText($VerPath, $Utf8) | ConvertFrom-Json } catch { return $null } }

$coveWin = [IntPtr]::Zero   # Cove's window while it is minimised or hidden for a game
$tray = $null
$front = $null              # a just-launched game waiting for its window, to be brought to the front
$frontUntil = Get-Date
$trayMin = $false; $trayClose = $false   # the two tray switches in Settings > Playing
$bye = $false
function Restore-Cove {   # after a game: put the window back the way it was before
  if ($script:tray) { $script:tray.Visible = $false }
  if ($HasWin -and $script:coveWin -ne [IntPtr]::Zero) { [void][CoveWin]::ShowWindow($script:coveWin, 9); [CoveWin]::Front($script:coveWin); $script:coveWin = [IntPtr]::Zero }
}
function Open-Cove {   # from the tray: the window if there is one, a new one if it was closed
  $h = $script:coveWin; if ($h -eq [IntPtr]::Zero -or -not [CoveWin]::IsWindow($h)) { $h = [CoveWin]::Find($true) }
  $script:coveWin = $h; $script:quitAt = $null; $script:lastSeen = Get-Date
  if ($h -ne [IntPtr]::Zero) { Restore-Cove } else { $script:tray.Visible = $false; Start-Process 'msedge.exe' "--app=$Url --autoplay-policy=no-user-gesture-required" }
}
function Show-Tray {   # Cove's icon by the clock: click to open, right-click for the menu
  Add-Type -AssemblyName System.Windows.Forms, System.Drawing
  if (-not $script:tray) {
    $script:tray = New-Object System.Windows.Forms.NotifyIcon
    $script:tray.Icon = New-Object System.Drawing.Icon (Join-Path $App 'cove.ico')
    $script:tray.Text = 'Cove'
    $script:tray.add_MouseClick({ param($o, $e) if ($e.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Open-Cove } })
    $m = New-Object System.Windows.Forms.ContextMenuStrip
    $open = $m.Items.Add('Open Cove'); $open.add_Click({ Open-Cove })
    $quit = $m.Items.Add('Quit Cove'); $quit.add_Click({ $script:bye = $true })
    $script:tray.ContextMenuStrip = $m
  }
  $script:tray.Visible = $true
}
function Hide-Cove($how) {
  if (-not $HasWin -or $how -eq 'stay') { return }
  $h = [CoveWin]::Find()
  if ($h -eq [IntPtr]::Zero) { return }
  $script:coveWin = $h
  if ($how -eq 'tray') { Show-Tray; [void][CoveWin]::ShowWindow($h, 0) } else { [void][CoveWin]::ShowWindow($h, 6) }
}
function Leave {   # an icon left behind would sit by the clock until the mouse passes over it
  if ($script:tray) { $script:tray.Visible = $false; $script:tray.Dispose() }
}
function Watch-Tray {
  if (-not $HasWin) { return }
  if ($script:bye) {
    $h = [CoveWin]::Find($true); if ($h -ne [IntPtr]::Zero) { [CoveWin]::Close($h) }
    Leave; $listener.Stop(); exit
  }
  if ($script:tray -and $script:tray.Visible) {   # opened again some other way (the shortcut): the icon is no longer needed
    $h = [CoveWin]::Find(); if ($h -ne [IntPtr]::Zero -and -not [CoveWin]::IsIconic($h)) { $script:tray.Visible = $false; $script:coveWin = [IntPtr]::Zero }
  }
  if ($script:trayMin -and $running.Count -eq 0) {
    $h = [CoveWin]::Find(); if ($h -ne [IntPtr]::Zero -and [CoveWin]::IsIconic($h)) { Hide-Cove 'tray' }
  }
}

$running = New-Object System.Collections.ArrayList   # launched games still open
$done = New-Object System.Collections.ArrayList      # finished sessions waiting for the UI to collect
$lastSeen = Get-Date
$quitAt = $null

function Send($res, [int]$code, [byte[]]$bytes, $type, $cache = 'no-store') {
  $res.StatusCode = $code
  $res.ContentType = $type
  $res.Headers['Cache-Control'] = $cache
  $res.Headers['X-Content-Type-Options'] = 'nosniff'; $res.Headers['X-Frame-Options'] = 'DENY'; $res.Headers['Referrer-Policy'] = 'no-referrer'   # no other site can frame Cove and click it for you
  $res.ContentLength64 = $bytes.Length
  $res.OutputStream.Write($bytes, 0, $bytes.Length)
  $res.Close()
}
function Json($res, $obj, [int]$code = 200) {
  Send $res $code $Utf8.GetBytes((ConvertTo-Json -InputObject $obj -Depth 6 -Compress)) 'application/json'
}
function Copy-Tree($src, $dst) {
  # merges src into dst, overwriting same-named files; never deletes
  $n = 0
  if (Test-Path -LiteralPath $src -PathType Leaf) {
    [void](New-Item -ItemType Directory -Force -Path (Split-Path $dst))
    Copy-Item -LiteralPath $src -Destination $dst -Force
    return 1
  }
  if (-not (Test-Path -LiteralPath $src)) { return 0 }
  $root = (Resolve-Path -LiteralPath $src).Path.TrimEnd('\', '/')
  foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Force) {
    $to = Join-Path $dst $f.FullName.Substring($root.Length + 1)
    [void](New-Item -ItemType Directory -Force -Path (Split-Path $to))
    Copy-Item -LiteralPath $f.FullName -Destination $to -Force
    $n++
  }
  return $n
}
function Walk($dir, [int]$depth, $exts, $out, [int]$rootLen) {
  # lists files under $dir; never descends into romfs (an unpacked game's assets: tens of thousands of files)
  try { $di = New-Object IO.DirectoryInfo $dir; $files = $di.GetFiles(); $dirs = $di.GetDirectories() } catch { return }
  foreach ($f in $files) {
    if (-not $exts -or $exts -contains $f.Extension.ToLower()) { [void]$out.Add(@{ p = $f.FullName.Substring($rootLen); s = $f.Length }) }
  }
  if ($depth -le 0) { return }
  foreach ($d in $dirs) {
    if ($d.Name -eq 'romfs' -or ($d.Attributes -band [IO.FileAttributes]::Hidden)) { continue }
    Walk $d.FullName ($depth - 1) $exts $out $rootLen
  }
}
function Read-Shared($p) {   # a launcher may have its own files open: read them without locking it out
  if (-not (Test-Path -LiteralPath $p)) { return '' }
  try {
    $fs = [IO.File]::Open($p, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]'ReadWrite, Delete')
    try { return (New-Object IO.StreamReader($fs, $Utf8)).ReadToEnd() } finally { $fs.Dispose() }
  } catch { return '' }
}
# Epic keeps its games in one of three places, depending on the launcher's age. This only hands the files to the page, which works out the games.
function Steam-Libs {   # every folder Steam keeps games in; the first is Steam's own
  $sp = [string](Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
  $l = @([IO.Path]::GetFullPath($sp)); $vdf = Join-Path $sp 'steamapps\libraryfolders.vdf'
  if (Test-Path -LiteralPath $vdf) { $l += @([regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"') | ForEach-Object { [IO.Path]::GetFullPath(($_.Groups[1].Value -replace '\\\\', '\')) } | Where-Object { $l -notcontains $_ }) }
  return $l
}
function Store-Stamp {   # one line that changes when a game is installed or removed in any launcher; much lighter than reading them all
  $s = @()
  try { foreach ($l in @(Steam-Libs)) { foreach ($m in @(Get-ChildItem -LiteralPath (Join-Path $l 'steamapps') -Filter 'appmanifest_*.acf' -ErrorAction SilentlyContinue)) { $s += $m.Name + (Steam-Ready (Read-Shared $m.FullName)) } } } catch {}
  $new = Join-Path $env:LOCALAPPDATA 'com.epicgames.eglv2\installations.jsonl'
  $files = @(Get-Item -LiteralPath $new -ErrorAction SilentlyContinue)
  foreach ($d in 'Epic\EpicGamesLauncher\Data\Manifests', 'Epic\EpicOnlineServicesShared\InstallHelper\InstalledItems', 'Riot Games\Metadata') { $files += @(Get-ChildItem -LiteralPath (Join-Path $env:ProgramData $d) -ErrorAction SilentlyContinue) }
  foreach ($f in $files) { if ($f) { $s += $f.Name + $f.LastWriteTimeUtc.Ticks } }
  foreach ($k in 'GOG.com\Games', 'Ubisoft\Launcher\Installs', 'EA Games', 'Microsoft\Windows\CurrentVersion\Uninstall') { $s += @(Get-ChildItem ('HKLM:\SOFTWARE\WOW6432Node\' + $k) -ErrorAction SilentlyContinue | ForEach-Object { $_.PSChildName }) }
  $s += @(Get-ChildItem 'HKLM:\SOFTWARE\EA Games' -ErrorAction SilentlyContinue | ForEach-Object { $_.PSChildName })
  try { $x = New-Object System.Collections.ArrayList; Xbox-Games $x; $s += @($x | ForEach-Object { $_.dir }) } catch {}
  return ($s -join '|')
}
function Steam-Ready($acf) { $f = [regex]::Match([string]$acf, '"StateFlags"\s+"(\d+)"'); return (-not $f.Success) -or (([long]$f.Groups[1].Value -band 4) -ne 0) }   # 4 = fully installed; a first download does not have it yet, a game waiting for an update does
function Epic-Files {
  $new = Join-Path $env:LOCALAPPDATA 'com.epicgames.eglv2'; $old = Join-Path $env:ProgramData 'Epic\EpicGamesLauncher\Data'
  $e = @{ log = (Read-Shared (Join-Path $new 'installations.jsonl')); catalog = (Read-Shared (Join-Path $new 'cache\prod\catalog-cache.json')); oldcat = (Read-Shared (Join-Path $old 'Catalog\catcache.bin')) }
  $items = @(); $egi = @(); $libs = @(); $time = @()
  foreach ($d in @((Join-Path $new 'import-scan\v1-items'), (Join-Path $old 'Manifests'))) { foreach ($f in @(Get-ChildItem -LiteralPath $d -Filter '*.item' -ErrorAction SilentlyContinue)) { $items += [string](Read-Shared $f.FullName) } }
  foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $env:ProgramData 'Epic\EpicOnlineServicesShared\InstallHelper\InstalledItems') -Filter '*.egi' -ErrorAction SilentlyContinue)) { $egi += [string](Read-Shared $f.FullName) }
  foreach ($a in @(Get-ChildItem -LiteralPath (Join-Path $new 'cache\prod\account') -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1)) {
    $libs += [string]((Read-Shared (Join-Path $a.FullName 'library-cache.json')) -replace '"(stateToken|data)"\s*:\s*"[^"]*"', '"$1":""')   # the ownership seal is Epic's business, not the page's
    $time += [string](Read-Shared (Join-Path $a.FullName 'playtime-cache.json'))
  }
  $e.items = @($items); $e.egi = @($egi); $e.library = @($libs); $e.playtime = @($time)
  $e.here = [bool]((Test-Path -LiteralPath $new) -or (Test-Path -LiteralPath $old))
  return $e
}
function Reg-Kids($path) { return @(Get-ChildItem $path -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue }) }
function Xbox-Games($out) {
  foreach ($dr in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady })) {
    $f = Join-Path $dr.RootDirectory.FullName '.GamingRoot'; if (-not (Test-Path -LiteralPath $f)) { continue }
    $b = [IO.File]::ReadAllBytes($f); if ($b.Length -lt 10) { continue }
    $root = Join-Path $dr.RootDirectory.FullName ([Text.Encoding]::Unicode.GetString($b, 8, $b.Length - 8).Split([char]0)[0])
    foreach ($g in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue)) {
      $x = Read-Shared (Join-Path $g.FullName 'Content\MicrosoftGame.config')
      if ($x) { [void]$out.Add(@{ store = 'xboxpc'; id = ''; name = $g.Name; xml = $x; dir = (Join-Path $g.FullName 'Content') }) }   # the page works out the app's address from this file
    }
  }
}
function Other-Stores($out, $log) {   # each launcher on its own, so one odd entry never hides the rest
  try {
    foreach ($k in @(Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\Ubisoft\Launcher\Installs' -ErrorAction SilentlyContinue)) {
      $d = [string](Get-ItemProperty $k.PSPath).InstallDir; if (-not $d) { continue }
      $d = [IO.Path]::GetFullPath($d).TrimEnd('\'); if ($d -match '\\steamapps\\' -or -not (Test-Path -LiteralPath $d)) { continue }
      [void]$out.Add(@{ store = 'ubisoft'; id = $k.PSChildName; name = (Split-Path $d -Leaf); uri = 'uplay://launch/' + $k.PSChildName + '/0'; dir = $d })
    }
  } catch { [void]$log.Add('Ubisoft: ' + $_.Exception.Message) }
  try {
    $ea = @{}
    foreach ($g in @(Reg-Kids 'HKLM:\SOFTWARE\WOW6432Node\EA Games') + @(Reg-Kids 'HKLM:\SOFTWARE\EA Games')) {
      $d = ([string]$g.'Install Dir').TrimEnd('\'); if (-not $d -or $ea[$d] -or $d -match '\\steamapps\\') { continue }
      $id = [regex]::Match((Read-Shared (Join-Path $d '__Installer\installerdata.xml')), '(?i)<contentID>\s*([^<\s]+)').Groups[1].Value
      if (-not $id) { continue }
      $ea[$d] = 1; $n = [string]$g.DisplayName; if (-not $n) { $n = Split-Path $d -Leaf }
      [void]$out.Add(@{ store = 'ea'; id = $id; name = $n; uri = 'origin2://game/launch?offerIds=' + $id; dir = $d })
    }
  } catch { [void]$log.Add('EA: ' + $_.Exception.Message) }
  try {
    $un = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    $bn = [string](Get-ItemProperty ($un + '\Battle.net') -ErrorAction SilentlyContinue).InstallLocation
    $codes = @{ prometheus = 'Pro'; fenris = 'Fen'; diablo3 = 'D3'; hero = 'Hero'; heroes = 'Hero'; hs_beta = 'WTCG'; s1 = 'S1'; s2 = 'S2'; w3 = 'W3'; w1r = 'W1R'; w2r = 'W2R'; wow = 'WoW'; wow_classic = 'WoWC'; wow_classic_era = 'WoWC'; osi = 'OSI'; anbs = 'ANBS'; auks = 'AUKS'; odin = 'ODIN'; lazarus = 'LAZR'; zeus = 'ZEUS'; fore = 'FORE'; viper = 'VIPR'; rtro = 'RTRO'; wlby = 'WLBY' }
    if ($bn) {
      foreach ($g in @(Reg-Kids $un)) {
        $u = [regex]::Match([string]$g.UninstallString, '--uid=([\w]+)').Groups[1].Value
        if (-not $u -or -not $codes[$u]) { continue }
        [void]$out.Add(@{ store = 'battlenet'; id = $u; name = [string]$g.DisplayName; uri = (Join-Path $bn 'Battle.net.exe'); args = '--exec="launch ' + $codes[$u] + '"'; dir = [string]$g.InstallLocation })
      }
    }
  } catch { [void]$log.Add('Battle.net: ' + $_.Exception.Message) }
  try {
    $rd = Join-Path $env:ProgramData 'Riot Games'
    $rc = [regex]::Match((Read-Shared (Join-Path $rd 'RiotClientInstalls.json')), '"rc_(?:default|live)"\s*:\s*"([^"]+)"').Groups[1].Value -replace '\\\\', '\' -replace '/', '\'
    $names = @{ valorant = 'VALORANT'; league_of_legends = 'League of Legends'; bacon = 'Legends of Runeterra'; lion = '2XKO' }
    if ($rc) {
      foreach ($m in @(Get-ChildItem -LiteralPath (Join-Path $rd 'Metadata') -Directory -ErrorAction SilentlyContinue)) {
        $p = $m.Name.Split('.'); if ($p.Count -lt 2 -or $p[1] -ne 'live' -or -not $names[$p[0]]) { continue }
        $y = Read-Shared (Join-Path $m.FullName ($m.Name + '.product_settings.yaml'))
        $d = [regex]::Match($y, 'product_install_full_path:\s*"([^"]+)"').Groups[1].Value -replace '/', '\'
        if (-not $d -or -not (Test-Path -LiteralPath $d)) { continue }
        [void]$out.Add(@{ store = 'riot'; id = $p[0]; name = $names[$p[0]]; uri = $rc; args = '--launch-product=' + $p[0] + ' --launch-patchline=live'; dir = $d })
      }
    }
  } catch { [void]$log.Add('Riot: ' + $_.Exception.Message) }
  try {
    Xbox-Games $out
  } catch { [void]$log.Add('Xbox: ' + $_.Exception.Message) }
}
function Pick($kind) {
  if ($env:COVE_PICK) { return $env:COVE_PICK }   # test hook
  Add-Type -AssemblyName System.Windows.Forms
  $owner = New-Object System.Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false; Opacity = 0; StartPosition = 'CenterScreen' }
  $owner.Show()
  if ($HasWin) { [CoveWin]::Front($owner.Handle) }   # the helper runs hidden, so Windows would otherwise open the dialog behind Cove
  try {
    if ($kind -eq 'folder') {
      $d = New-Object System.Windows.Forms.FolderBrowserDialog
      $d.Description = 'Choose a folder'
      if ($d.ShowDialog($owner) -eq 'OK') { return $d.SelectedPath }
    } else {
      $d = New-Object System.Windows.Forms.OpenFileDialog
      if ($kind -eq 'exe') { $d.Filter = 'Programs (*.exe)|*.exe|All files|*.*' }
      if ($kind -eq 'wall') { $d.Filter = 'Images and videos|*.png;*.jpg;*.jpeg;*.webp;*.gif;*.mp4;*.webm' }
      if ($kind -eq 'image') { $d.Filter = 'Images|*.png;*.jpg;*.jpeg;*.webp;*.gif' }
      if ($d.ShowDialog($owner) -eq 'OK') { return $d.FileName }
    }
  } finally { $owner.Close() }
  return ''
}
function Cove-Link($path) {
  $sh = New-Object -ComObject WScript.Shell; $lnk = $sh.CreateShortcut($path)
  $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'   # runs Cove.vbs, which starts the helper with no window at all
  $lnk.Arguments = '"' + (Join-Path $App 'Cove.vbs') + '"'
  $lnk.WorkingDirectory = $App; $lnk.IconLocation = (Join-Path $App 'cove.ico'); $lnk.Save()
  if ($HasWin) { try { [CoveWin]::LinkId($path, 'CALINADO.Cove') } catch {} }
}
function Fix-Links {   # older shortcuts started PowerShell or Cove.bat, which flashes a console; point them at the hidden starter
  $sh = New-Object -ComObject WScript.Shell
  $dirs = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'), (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned'))
  foreach ($f in @(Get-ChildItem -LiteralPath $dirs -Filter '*.lnk' -Recurse -Depth 2 -ErrorAction SilentlyContinue)) {
    try {
      $l = $sh.CreateShortcut($f.FullName); $s = $l.TargetPath + ' ' + $l.Arguments
      if ($s.IndexOf($App, [StringComparison]::OrdinalIgnoreCase) -ge 0 -and $s -match '(?i)server\.ps1|Cove\.bat' -and $l.TargetPath -notmatch '(?i)wscript') { Cove-Link $f.FullName }
    } catch {}
  }
  # cove:// starts Cove from its reconnect screen; it takes no arguments, so a link can do nothing else
  $k = 'HKCU:\Software\Classes\cove'; $cmd = '"' + $env:SystemRoot + '\System32\wscript.exe" "' + (Join-Path $App 'Cove.vbs') + '"'
  if ((Get-ItemProperty -LiteralPath "$k\shell\open\command" -ErrorAction SilentlyContinue).'(default)' -ne $cmd) {
    [void](New-Item -Path "$k\shell\open\command" -Force)
    Set-ItemProperty -LiteralPath $k -Name '(default)' -Value 'URL:Cove'; Set-ItemProperty -LiteralPath $k -Name 'URL Protocol' -Value ''
    Set-ItemProperty -LiteralPath "$k\shell\open\command" -Name '(default)' -Value $cmd
  }
}
$linksFixed = $false; $kept = $false
function Tag-Cove {   # gives Cove's window its own taskbar identity; repeated because Edge can put its own back
  if (-not $HasWin) { return }
  try {
    $h = [CoveWin]::Find()
    if ($h -ne [IntPtr]::Zero) { [CoveWin]::Tag($h, 'CALINADO.Cove', ('"' + $env:SystemRoot + '\System32\wscript.exe" "' + (Join-Path $App 'Cove.vbs') + '"'), ((Join-Path $App 'cove.ico') + ',0'), 'Cove') }
  } catch {}
}
function Sweep {
  $exited = $false
  foreach ($r in @($running)) {
    if (-not $r.p) {   # started through Steam, Epic or GOG: wait for a program from the game's own folder to appear, then follow that
      $d = ([string]$r.dir).TrimEnd('\') + '\'
      $hit = $null
      if ($d.Length -gt 3) { $hit = Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($d, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1 }
      if ($hit) { $r.p = $hit; $script:front = $hit; $script:frontUntil = (Get-Date).AddSeconds(20) }
      elseif (((Get-Date) - $r.t).TotalSeconds -gt 180) { [void]$done.Add(@{ id = $r.id; s = 0 }); $running.Remove($r) }   # never seen: stop waiting, but leave Cove where it is
      continue
    }
    if ($r.p.HasExited) {
      [void]$done.Add(@{ id = $r.id; s = [int]((Get-Date) - $r.t).TotalSeconds })
      $running.Remove($r)
      $exited = $true
    }
  }
  if ($exited -and $running.Count -eq 0) { Restore-Cove }   # last game closed: Cove comes back by itself
}

# Discord Rich Presence over Discord's local pipe. Frames are: int32 opcode, int32 length, JSON.
$script:dpipe = $null; $script:dclient = ''; $script:presence = $false
function Discord-Send([int]$op, $obj) {
  $json = $Utf8.GetBytes((ConvertTo-Json -InputObject $obj -Depth 8 -Compress))
  $buf = New-Object byte[] (8 + $json.Length)
  [BitConverter]::GetBytes([int]$op).CopyTo($buf, 0)
  [BitConverter]::GetBytes([int]$json.Length).CopyTo($buf, 4)
  $json.CopyTo($buf, 8)
  $script:dpipe.Write($buf, 0, $buf.Length)
  $script:dpipe.Flush()
  $in = New-Object byte[] 16384
  $t = $script:dpipe.ReadAsync($in, 0, $in.Length)
  if ($t.Wait(3000) -and $t.Result -gt 8) { return $Utf8.GetString($in, 8, $t.Result - 8) }
  return ''
}
function Discord-Set($clientId, $activity) {
  if ($script:dpipe -and ($script:dclient -ne $clientId -or -not $script:dpipe.IsConnected)) { $script:dpipe.Dispose(); $script:dpipe = $null }
  if (-not $script:dpipe) {
    foreach ($i in 0..9) {
      $p = New-Object System.IO.Pipes.NamedPipeClientStream('.', "discord-ipc-$i", [System.IO.Pipes.PipeDirection]::InOut, [System.IO.Pipes.PipeOptions]::Asynchronous)
      try { $p.Connect(300); $script:dpipe = $p; break } catch { $p.Dispose() }
    }
    if (-not $script:dpipe) { throw 'Discord is not running on this PC' }
    $script:dclient = $clientId
    $r = Discord-Send 0 @{ v = 1; client_id = [string]$clientId }
    if ($r -notmatch 'READY') { $script:dpipe.Dispose(); $script:dpipe = $null; throw "Discord did not accept that Application ID. $r" }
  }
  $msg = @{ cmd = 'SET_ACTIVITY'; nonce = [guid]::NewGuid().ToString(); args = @{ pid = $PID; activity = $activity } }
  try { $r = Discord-Send 1 $msg } catch {
    # Discord was closed or restarted since the last update: reconnect once and try again
    try { $script:dpipe.Dispose() } catch {}
    $script:dpipe = $null
    if (-not $script:retrying) { $script:retrying = $true; try { Discord-Set $clientId $activity } finally { $script:retrying = $false }; return }
    throw
  }
  if ($r -match '"evt"\s*:\s*"ERROR"') { throw "Discord rejected the status. $r" }
}

function Handle($ctx) {
  $req = $ctx.Request; $res = $ctx.Response
  $path = $req.Url.AbsolutePath
  if ($req.UserHostName -ne "localhost:$Port") { Json $res @{ error = 'bad host' } 403; return }
  if ($path -eq '/') {
    $html = [IO.File]::ReadAllText((Join-Path $App 'index.html'), $Utf8).Replace('__TOKEN__', $Token)
    Send $res 200 $Utf8.GetBytes($html) 'text/html; charset=utf-8'; return
  }
  if ($path -eq '/sw.js') { Send $res 200 $Utf8.GetBytes($SwJs) 'text/javascript; charset=utf-8'; return }
  if ($path -eq '/cove.ico') { Send $res 200 ([IO.File]::ReadAllBytes((Join-Path $App 'cove.ico'))) 'image/x-icon'; return }
  if ($req.Headers['X-Token'] -ne $Token -and $req.QueryString['t'] -ne $Token) { Json $res @{ error = 'bad token' } 403; return }

  if ($path -eq '/file') {   # pictures and video wallpapers only
    $p = $req.QueryString['p']
    $types = @{ '.png' = 'image/png'; '.jpg' = 'image/jpeg'; '.jpeg' = 'image/jpeg'; '.webp' = 'image/webp'; '.gif' = 'image/gif'; '.mp4' = 'video/mp4'; '.webm' = 'video/webm' }
    $t = $types[[IO.Path]::GetExtension($p).ToLower()]
    if ($t -and (Test-Path -LiteralPath $p -PathType Leaf) -and (Get-Item -LiteralPath $p).Length -lt 314572800) { Send $res 200 ([IO.File]::ReadAllBytes($p)) $t 'private, max-age=600' } else { Json $res @{ error = 'not found' } 404 }
    return
  }

  $body = (New-Object IO.StreamReader($req.InputStream, $Utf8)).ReadToEnd()
  $statePath = Join-Path $Data 'state.json'
  if ($path -eq '/api/state') {
    if ($req.HttpMethod -eq 'POST') {
      [void](New-Item -ItemType Directory -Force -Path $Data)
      if (-not $body.TrimStart().StartsWith('{')) { throw 'Those settings look incomplete, so they were not saved' }
      if (-not $script:kept -and (Test-Path -LiteralPath $statePath)) { $script:kept = $true; Copy-Item -LiteralPath $statePath -Destination (Join-Path $Data 'state.previous.json') -Force }   # what you had when Cove opened
      [IO.File]::WriteAllText("$statePath.tmp", $body, $Utf8)
      Move-Item -LiteralPath "$statePath.tmp" -Destination $statePath -Force
      Json $res @{ ok = $true }
    } else {
      $f = $statePath
      if (-not (Test-Path -LiteralPath $f)) { $f = Join-Path $Data 'preset.json' }
      $txt = '{}'
      if (Test-Path -LiteralPath $f) { $txt = [IO.File]::ReadAllText($f, $Utf8) }
      $prev = Join-Path $Data 'state.previous.json'
      if (-not $txt.Trim([char]0, ' ', "`r", "`n").EndsWith('}') -and (Test-Path -LiteralPath $prev)) { $txt = [IO.File]::ReadAllText($prev, $Utf8) }   # cut off by a crash or power loss: use the last good copy
      Send $res 200 $Utf8.GetBytes($txt) 'application/json'
    }
    return
  }
  $j = $null
  if ($body) { $j = $body | ConvertFrom-Json }

  switch ($path) {
    '/api/info' {
      $ver = Get-Ver
      Tag-Cove
      $sm = Join-Path ([Environment]::GetFolderPath('Programs')) 'Cove.lnk'   # a Start menu entry: Windows ties the taskbar button to it
      if (-not (Test-Path -LiteralPath $sm)) { try { Cove-Link $sm } catch {} }
      if (-not $script:linksFixed) { $script:linksFixed = $true; try { Fix-Links } catch {}; if ($HasWin) { try { [CoveWin]::Untag('CALINADO.Cove') } catch {} } }
      # RetroArch reads this on top of its own settings when Cove starts a game: Start + Select on the controller opens its menu
      $ra = Join-Path $Data 'retroarch-cove.cfg'
      # rewritten each start so every copy gets the current lines: sound on, not muted, through the driver that follows Windows' default speakers
      [void](New-Item -ItemType Directory -Force -Path $Data); [IO.File]::WriteAllText($ra, "input_menu_toggle_gamepad_combo = `"4`"`r`naudio_enable = `"true`"`r`naudio_mute_enable = `"false`"`r`naudio_driver = `"xaudio`"`r`naudio_device = `"`"`r`n")
      Json $res @{ v = 14; prog = $env:ProgramData; version = [string]$ver.version; repo = [string]$ver.repo; sep = [string][IO.Path]::DirectorySeparatorChar; app = $App; appdata = $env:APPDATA; local = $env:LOCALAPPDATA
        docs = [Environment]::GetFolderPath('MyDocuments'); desktop = [Environment]::GetFolderPath('Desktop') }
    }
    '/api/ping' { Sweep; Tag-Cove; $d = @($done); $done.Clear(); Json $res @{ done = $d; running = $running.Count; ids = @($running | ForEach-Object { $_.id }) } }
    '/api/tray' {   # min: minimising goes to the tray. close: closing does too. hide: put it away now
      $script:trayMin = [bool]$j.min; $script:trayClose = [bool]$j.close; Json $res @{ ok = $true }
      if ($j.hide) { Hide-Cove 'tray' }
    }
    '/api/quit' { $script:quitAt = (Get-Date).AddSeconds(8); Json $res @{ ok = $true } }
    '/api/exists' { Json $res @{ r = @($j.paths | ForEach-Object { [bool]($_ -and (Test-Path -LiteralPath $_)) }) } }
    '/api/mkdir' { foreach ($p in $j.paths) { [void](New-Item -ItemType Directory -Force -Path $p) }; Json $res @{ ok = $true } }
    '/api/pick' { Json $res @{ path = [string](Pick $j.kind) } }
    '/api/locate' {   # a browser never says where a dropped file lives, so look for one with the same name and size
      $want = [IO.Path]::GetFileName([string]$j.name); $size = [long]$j.size; $sw = [Diagnostics.Stopwatch]::StartNew(); $hit = $null; $seen = @{}
      $q = New-Object System.Collections.Queue
      $starts = @($j.roots) + @([Environment]::GetFolderPath('Desktop'), (Join-Path $env:USERPROFILE 'Downloads'), $env:ProgramFiles, ${env:ProgramFiles(x86)}) + @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady } | ForEach-Object { $_.RootDirectory.FullName })
      foreach ($d in $starts) { if ($d) { $q.Enqueue(@([string]$d, 0)) } }
      while ($q.Count -and -not $hit -and $sw.ElapsedMilliseconds -lt 12000) {   # ponytail: breadth-first walk with a time cap; an index would be faster if this is ever too slow
        $d, $n = $q.Dequeue(); $k = $d.ToLowerInvariant().TrimEnd('\'); if ($seen[$k]) { continue }; $seen[$k] = 1
        try {
          $f = Join-Path $d $want
          if ([IO.File]::Exists($f) -and (New-Object IO.FileInfo $f).Length -eq $size) { $hit = $f; break }
          if ($n -lt 6) { foreach ($c in [IO.Directory]::EnumerateDirectories($d)) { if ($c -notmatch '\\(Windows|\$Recycle\.Bin|System Volume Information|WinSxS|node_modules|\.git)$') { $q.Enqueue(@($c, ($n + 1))) } } }
        } catch {}
      }
      Json $res @{ path = $hit }
    }
    '/api/drop' {   # a game dropped onto the window becomes a shortcut in Cove's PC folder
      $pc = Join-Path ([string]$j.lib) 'ROMs\PC'; [void](New-Item -ItemType Directory -Force -Path $pc)
      if ($j.from) {   # picked from the Start menu list: only shortcuts, and only from there
        $src = [IO.Path]::GetFullPath([string]$j.from); $okd = @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('CommonPrograms')) | Where-Object { $_ -and $src.StartsWith($_.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) }
        if (-not $okd -or @('.lnk', '.url') -notcontains [IO.Path]::GetExtension($src).ToLowerInvariant()) { throw 'not a Start menu shortcut' }
        $to = Join-Path $pc ([IO.Path]::GetFileName($src)); Copy-Item -LiteralPath $src -Destination $to -Force; Json $res @{ path = $to }; break
      }
      if ($j.exe) {
        $exe = [string]$j.exe
        if ([IO.Path]::GetExtension($exe) -ne '.exe' -or -not (Test-Path -LiteralPath $exe)) { throw 'not a program' }
        $name = ''; try { $name = [Diagnostics.FileVersionInfo]::GetVersionInfo($exe).ProductName } catch {}
        if (-not $name -or $name -match '(?i)^(unity|unreal|microsoft|windows|game|launcher)') { $name = Split-Path (Split-Path $exe -Parent) -Leaf }   # engine names make poor titles: use the game's folder
        $ext = '.lnk'
      } else {
        $name = [IO.Path]::GetFileNameWithoutExtension([string]$j.name); $ext = [IO.Path]::GetExtension([string]$j.name).ToLowerInvariant()
        if ($ext -ne '.lnk' -and $ext -ne '.url') { throw 'not a shortcut' }
      }
      $name = ($name -replace '[\\/:*?"<>|]', '_').Trim(); if (-not $name) { $name = 'Game' }
      $path = Join-Path $pc ($name + $ext); $i = 2
      while (Test-Path -LiteralPath $path) { $path = Join-Path $pc ("$name ($i)" + $ext); $i++ }
      if ($j.exe) {
        $sh = New-Object -ComObject WScript.Shell; $lnk = $sh.CreateShortcut($path)
        $lnk.TargetPath = $exe; $lnk.WorkingDirectory = Split-Path $exe -Parent; $lnk.IconLocation = $exe; $lnk.Save()
      } else { [IO.File]::WriteAllBytes($path, [Convert]::FromBase64String([string]$j.data)) }
      Json $res @{ path = $path }
    }
    '/api/ls' {
      $root = $j.path; $out = New-Object System.Collections.ArrayList
      if ($root -and (Test-Path -LiteralPath $root)) {
        $root = (Resolve-Path -LiteralPath $root).Path.TrimEnd('\', '/')
        Walk $root ([int]$j.depth) $j.exts $out ($root.Length + 1)
      }
      Json $res @{ root = $root; items = $out.ToArray() }
    }
    '/api/browse' {   # folder browser for the UI: drives when path is empty
      $p = [string]$j.path
      if (-not $p) {
        Json $res @{ path = ''; parent = ''; files = @(); dirs = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object { $_.Name }) }
      } else {
        $di = New-Object IO.DirectoryInfo $p
        $parent = ''
        if ($di.Parent) { $parent = $di.Parent.FullName }
        $dirs = @($di.GetDirectories() | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::Hidden) } | ForEach-Object { $_.Name })
        $files = @($di.GetFiles() | Where-Object { $j.exts -contains $_.Extension.ToLower() } | ForEach-Object { $_.Name })
        Json $res @{ path = $di.FullName; parent = $parent; dirs = $dirs; files = $files }
      }
    }
    '/api/trash' {   # Recycle Bin only, and only inside the library or a games folder listed in state.json
      $st = [IO.File]::ReadAllText($statePath, $Utf8) | ConvertFrom-Json
      $p = [IO.Path]::GetFullPath([string]$j.path)
      $ok = $false
      foreach ($r in (@($st.roots) + @($st.library))) {
        if ($r -and $p.StartsWith([IO.Path]::GetFullPath($r).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { $ok = $true }
      }
      if (-not $ok) { throw 'That is not inside one of your game folders' }
      Add-Type -AssemblyName Microsoft.VisualBasic
      if (Test-Path -LiteralPath $p -PathType Container) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($p, 'OnlyErrorDialogs', 'SendToRecycleBin') }
      else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($p, 'OnlyErrorDialogs', 'SendToRecycleBin') }
      Json $res @{ ok = $true }
    }
    '/api/move' {   # never overwrites: a file that already exists at the destination is skipped
      $moved = 0; $skipped = 0
      foreach ($m in $j.moves) {
        if ((Test-Path -LiteralPath $m.to) -or -not (Test-Path -LiteralPath $m.from)) { $skipped++; continue }
        [void](New-Item -ItemType Directory -Force -Path (Split-Path $m.to))
        Move-Item -LiteralPath $m.from -Destination $m.to
        $moved++
      }
      Json $res @{ moved = $moved; skipped = $skipped }
    }
    '/api/copy' {   # ponytail: runs inline and blocks the UI while copying; move to a job if big save folders get slow
      $n = 0
      if ($j.items) { foreach ($i in $j.items) { $n += Copy-Tree (Join-Path $j.from $i) (Join-Path $j.to $i) } }
      else { $n = Copy-Tree $j.from $j.to }
      Json $res @{ files = $n }
    }
    '/api/launch' {
      if ($j.uri) {
        $a = @{ FilePath = [string]$j.uri }
        if ($j.uri -notmatch '^[a-z][\w.+-]+:') { $a.WorkingDirectory = Split-Path ([string]$j.uri) }   # a plain program path, as GOG gives
        if ($j.args) { $a.ArgumentList = [string]$j.args }
        Start-Process @a
        [void]$running.Add(@{ id = $j.id; p = $null; dir = [string]$j.dir; t = Get-Date })
        Hide-Cove ([string]$j.after)
        Json $res @{ ok = $true }; break
      }
      $a = @{ FilePath = $j.exe; PassThru = $true }
      if ($j.args) { $a.ArgumentList = $j.args }
      if ($j.cwd) { $a.WorkingDirectory = $j.cwd }
      $p = Start-Process @a
      if ($j.free) { Json $res @{ ok = $true }; break }   # a browser window: nothing to follow or wait for
      if ($p) { [void]$running.Add(@{ id = $j.id; p = $p; t = Get-Date }); $script:front = $p; $script:frontUntil = (Get-Date).AddSeconds(20) }
      Hide-Cove ([string]$j.after)
      Json $res @{ ok = $true }
    }
    '/api/stamp' { Json $res @{ s = (Store-Stamp) } }
    '/api/stores' {   # installed games from Steam, Epic and GOG: name, how to start it, and its install folder
      $out = New-Object System.Collections.ArrayList; $seen = @{}; $log = @()
      try {
        $sp = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath
        $vdf = Join-Path $sp 'steamapps\libraryfolders.vdf'; $libs = @(Steam-Libs)
        foreach ($l in $libs) {
          $ms = @(); try { $ms = @(Get-ChildItem -LiteralPath (Join-Path $l 'steamapps') -Filter 'appmanifest_*.acf' -ErrorAction Stop) } catch { $log += 'Library ' + $l + ': skipped, ' + $_.Exception.Message; continue }   # a library on a drive that is unplugged right now
          $log += 'Library ' + $l + ': ' + $ms.Count + ' manifests'
          foreach ($m in $ms) {
            try {   # one unreadable manifest must not stop the rest
              $t = [IO.File]::ReadAllText($m.FullName); $f = @{}
              foreach ($k in 'appid', 'name', 'installdir') { $f[$k] = [regex]::Match($t, '"' + $k + '"\s+"([^"]*)"').Groups[1].Value }
              if (-not $f.appid -or $seen['s' + $f.appid] -or $f.name -match 'Redistributable|Proton|Steam Linux Runtime|Steamworks|SteamVR') { continue }
              $seen['s' + $f.appid] = 1
              $e = @{ store = 'steam'; id = $f.appid; name = $f.name; uri = 'steam://rungameid/' + $f.appid; dir = (Join-Path $l ('steamapps\common\' + $f.installdir)) }
              if (-not (Steam-Ready $t)) { $e.owned = $true; $e.getting = $true; $e.uri = 'steam://open/downloads' }   # still downloading for the first time
              [void]$out.Add($e)
            } catch { $log += '  could not read ' + $m.Name + ': ' + $_.Exception.Message }
          }
        }
      } catch { $log += 'Steam scan stopped: ' + $_.Exception.Message }
      foreach ($k in @(Get-ChildItem 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games' -ErrorAction SilentlyContinue)) {
        $g = Get-ItemProperty $k.PSPath
        if (-not $g.exe -or $g.dependsOn) { continue }   # dependsOn marks add-ons
        [void]$out.Add(@{ store = 'gog'; id = [string]$g.gameID; name = $g.gameName; uri = $g.exe; dir = [string]$g.path })
      }
      $more = New-Object System.Collections.ArrayList; Other-Stores $out $more; $log += @($more)
      $epic = @{}; try { $epic = Epic-Files } catch { $log += 'Epic files not read: ' + $_.Exception.Message }
      $log += 'Epic: new launcher list ' + ([string]$epic.log).Length + ' bytes, ' + @($epic.items).Count + ' older manifests, ' + @($epic.egi).Count + ' shared installs, library ' + ([string]@($epic.library)[0]).Length + ' bytes'
      $sid = ''
      try { $lu = [IO.File]::ReadAllText((Join-Path $sp 'config\loginusers.vdf')); $m = [regex]::Match($lu, '(?i)"(\d{17})"\s*\{[^}]*"MostRecent"\s+"1"'); if (-not $m.Success) { $m = [regex]::Match($lu, '"(\d{17})"') }; if ($m.Success) { $sid = $m.Groups[1].Value } } catch {}   # the signed-in Steam account, for listing games not installed
      $want = [string]$j.sid; if ($want -notmatch '^\d{17}$') { $want = $sid }
      try {   # Steam's own play time and last-played date for each game, from that account's settings on this PC
        $lc = [IO.File]::ReadAllText((Join-Path $sp ('userdata\' + ([decimal]$want - [decimal]'76561197960265728') + '\config\localconfig.vdf')))
        foreach ($g in $out) {
          if ($g.store -ne 'steam') { continue }
          foreach ($b in [regex]::Matches($lc, '"' + $g.id + '"\s*\{((?:[^{}]|\{[^{}]*\})*)\}')) {
            $pt = [regex]::Match($b.Groups[1].Value, '(?i)"Playtime"\s+"(\d+)"').Groups[1].Value; $lp = [regex]::Match($b.Groups[1].Value, '(?i)"LastPlayed"\s+"(\d+)"').Groups[1].Value
            if ($pt -or $lp) { if ($pt) { $g.mins = [int]$pt }; if ($lp) { $g.last = [long]$lp }; break }
          }
        }
      } catch { $log += 'Steam play times not read: ' + $_.Exception.Message }
      $accts = @(); try { foreach ($u in [regex]::Matches($lu, '"(\d{17})"\s*\{([^}]*)\}')) { $accts += @{ id = $u.Groups[1].Value; name = [regex]::Match($u.Groups[2].Value, '(?i)"PersonaName"\s+"([^"]*)"').Groups[1].Value } } } catch {}
      try { [IO.File]::WriteAllLines((Join-Path $Data 'stores-scan.txt'), [string[]](@('Steam: ' + $sp, 'vdf: ' + $vdf + ' found=' + (Test-Path -LiteralPath ([string]$vdf))) + $log + @('Account: ' + $sid, 'Games:') + @($out | ForEach-Object { '  [' + $_.store + '] ' + $_.id + ' ' + $_.name }))) } catch {}   # what the last scan found, for troubleshooting
      Json $res @{ games = @($out); epic = $epic; steamid = $sid; accounts = @($accts); libs = @($libs | ForEach-Object { [string]$_ }) }
    }
    '/api/discord' {
      Discord-Set ([string]$j.clientId) $j.activity
      $script:presence = [bool]$j.activity
      Json $res @{ ok = $true }
    }
    '/api/update' {   # only ever downloads the fixed file list from this copy's own repo, and keeps the old files
      $v = Get-Ver
      if (-not $v -or $v.repo -notmatch '^[\w.-]+/[\w.-]+$') { throw 'This copy has no update address' }
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $base = "https://raw.githubusercontent.com/$($v.repo)/main/"
      $tmp = Join-Path ([IO.Path]::GetTempPath()) ('Cove-update-' + $Token.Substring(0, 8))
      [void](New-Item -ItemType Directory -Force -Path $tmp)
      $ProgressPreference = 'SilentlyContinue'   # the progress bar alone makes downloads crawl in a hidden window
      foreach ($f in $AppFiles) { Invoke-WebRequest -Uri ($base + $f) -OutFile (Join-Path $tmp $f) -UseBasicParsing -TimeoutSec 60 }   # a stalled download gives up instead of freezing Cove
      $new = [IO.File]::ReadAllText((Join-Path $tmp 'version.json'), $Utf8) | ConvertFrom-Json
      if ($new.repo -ne $v.repo) { throw 'The update points to a different address, so it was not installed' }
      $page = [IO.File]::ReadAllText((Join-Path $tmp 'index.html'), $Utf8)
      if (-not $page.Contains('__TOKEN__') -or (Get-Item -LiteralPath (Join-Path $tmp 'server.ps1')).Length -lt 2000) { throw 'The download looks incomplete, so nothing was changed' }
      $bak = Join-Path $Data ('backup-' + $v.version)
      [void](New-Item -ItemType Directory -Force -Path $bak)
      foreach ($f in $AppFiles) { if (Test-Path -LiteralPath (Join-Path $App $f)) { Copy-Item -LiteralPath (Join-Path $App $f) -Destination $bak -Force } }
      foreach ($f in $AppFiles) { Copy-Item -LiteralPath (Join-Path $tmp $f) -Destination $App -Force }
      foreach ($b in @(Get-ChildItem -LiteralPath $Data -Directory -Filter 'backup-*' | Sort-Object LastWriteTime -Descending | Select-Object -Skip 5)) { try { Remove-Item -LiteralPath $b.FullName -Recurse -Force } catch {} }   # Cove's own old versions: the five newest are plenty
      Json $res @{ ok = $true; version = [string]$new.version }
      $script:restart = $true
    }
    '/api/fetch' {   # the page cannot call these scraper sites itself (browsers block it), so the helper does; fixed list only
      $u = [Uri][string]$j.url
      if ($u.Scheme -ne 'https' -or @('www.steamgriddb.com', 'api.igdb.com', 'id.twitch.tv', 'store.steampowered.com', 'api.steampowered.com') -notcontains $u.Host) { throw 'That address is not allowed' }
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $wc = New-Object System.Net.WebClient
      $wc.Encoding = $Utf8
      if ($j.headers) { foreach ($h in $j.headers.PSObject.Properties) { $wc.Headers[$h.Name] = [string]$h.Value } }
      if ($j.method -eq 'POST') { $txt = $wc.UploadString($u, [string]$j.body) } else { $txt = $wc.DownloadString($u) }
      Send $res 200 $Utf8.GetBytes($txt) 'application/json'
    }
    '/api/npdm' {   # reads a Switch game's title ID out of its unpacked exefs\main.npdm
      $b = [IO.File]::ReadAllBytes([string]$j.path)
      $o = [BitConverter]::ToInt32($b, 0x70)
      if ($o -lt 0 -or $o + 0x18 -gt $b.Length -or $Utf8.GetString($b, $o, 4) -ne 'ACI0') { throw 'Could not read the title ID' }
      Json $res @{ tid = [BitConverter]::ToUInt64($b, $o + 0x10).ToString('X16') }
    }
    '/api/modzip' {   # unpacks a mod zip and copies the mod folder into the game's mod directory
      $tmp = Join-Path ([IO.Path]::GetTempPath()) ('Cove-mod-' + [guid]::NewGuid().ToString('N'))
      Expand-Archive -LiteralPath ([string]$j.zip) -DestinationPath $tmp -Force
      $root = $tmp
      $name = [IO.Path]::GetFileNameWithoutExtension([string]$j.zip)
      $kids = @(Get-ChildItem -LiteralPath $tmp -Directory)
      $isMod = @($kids | Where-Object { @('romfs', 'exefs', 'cheats', 'romfs_ext') -contains $_.Name }).Count -gt 0
      if (-not $isMod -and $kids.Count -eq 1 -and @(Get-ChildItem -LiteralPath $tmp -File).Count -eq 0) { $root = $kids[0].FullName; $name = $kids[0].Name }
      $n = Copy-Tree $root (Join-Path ([string]$j.dest) $name)
      Remove-Item -LiteralPath $tmp -Recurse -Force
      Json $res @{ name = $name; files = $n }
    }
    '/api/core' {   # RetroArch and its cores, only ever from libretro's own build server
      [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
      $lb = 'https://buildbot.libretro.com/'
      $wc = New-Object System.Net.WebClient
      if ($j.kind -eq 'app') {
        $dest = Join-Path $env:LOCALAPPDATA 'Cove\Emulators'
        $exe = Join-Path $dest 'RetroArch-Win64\retroarch.exe'
        if (-not (Test-Path -LiteralPath $exe)) {
          [void](New-Item -ItemType Directory -Force -Path $dest)
          $tmp = Join-Path ([IO.Path]::GetTempPath()) 'Cove-RetroArch.7z'
          # ponytail: fixed stable version and an inline download that blocks the helper for a few minutes; bump the number when RetroArch moves on
          $wc.DownloadFile($lb + 'stable/1.22.2/windows/x86_64/RetroArch.7z', $tmp)
          # Windows' own tar reads .7z on Windows 11; older Windows cannot, and gets the message below
          $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
          if (Test-Path -LiteralPath $tar) { Start-Process -FilePath $tar -ArgumentList @('-xf', ('"' + $tmp + '"'), '-C', ('"' + $dest + '"')) -Wait -NoNewWindow }
          Remove-Item -LiteralPath $tmp -Force
          if (-not (Test-Path -LiteralPath $exe)) { throw 'This version of Windows could not unpack RetroArch. Install it from retroarch.com, then add it under Settings, Emulators.' }
        }
        Json $res @{ exe = $exe }
      } else {
        $n = [string]$j.name; $d = [string]$j.dir
        if ($n -notmatch '^[a-z0-9_]+$') { throw 'Bad core name' }
        if (-not (Test-Path -LiteralPath (Join-Path $d 'retroarch.exe'))) { throw 'That is not a RetroArch folder' }
        $cores = Join-Path $d 'cores'; $dll = Join-Path $cores ($n + '_libretro.dll')
        if ($j.kind -eq 'remove') { if (Test-Path -LiteralPath $dll) { Remove-Item -LiteralPath $dll -Force } }
        else {
          [void](New-Item -ItemType Directory -Force -Path $cores)
          $tmp = Join-Path ([IO.Path]::GetTempPath()) ($n + '_libretro.dll.zip')
          $wc.DownloadFile($lb + 'nightly/windows/x86_64/latest/' + $n + '_libretro.dll.zip', $tmp)
          Expand-Archive -LiteralPath $tmp -DestinationPath $cores -Force
          Remove-Item -LiteralPath $tmp -Force
        }
        Json $res @{ ok = $true }
      }
    }
    '/api/focus' {   # bring a running game's window back to the front
      $r = $running | Where-Object { $_.id -eq $j.id } | Select-Object -First 1
      if (-not $r) { throw 'That game is no longer running' }
      $r.p.Refresh()
      if ($HasWin -and $r.p.MainWindowHandle -ne [IntPtr]::Zero) { [CoveWin]::Front($r.p.MainWindowHandle) }
      Json $res @{ ok = $true }
    }
    '/api/stop' {    # ask a running game to close, the same as pressing its X (it can still ask to save)
      $r = $running | Where-Object { $_.id -eq $j.id } | Select-Object -First 1
      if ($r) { $r.p.Refresh(); [void]$r.p.CloseMainWindow() }
      Json $res @{ ok = $true }
    }
    '/api/open' { Start-Process 'explorer.exe' ('"' + $j.path + '"'); Json $res @{ ok = $true } }
    '/api/shortcut' {
      $name = ($j.name -replace '[\\/:*?"<>|]', '_')
      $path = Join-Path ([Environment]::GetFolderPath('Desktop')) "$name.lnk"
      if ($j.exe) {   # straight to a game: emulator + arguments
        $sh = New-Object -ComObject WScript.Shell; $lnk = $sh.CreateShortcut($path)
        $lnk.TargetPath = $j.exe; $lnk.Arguments = [string]$j.args; $lnk.WorkingDirectory = [string]$j.cwd; $lnk.Save()
      } else { Cove-Link $path }   # the launcher itself
      Json $res @{ ok = $true }
    }
    '/api/pack' {   # zip the app (no games, no personal paths) plus the look/custom-system preset
      $tmp = Join-Path ([IO.Path]::GetTempPath()) ('Cove-' + $Token.Substring(0, 8))
      $out = Join-Path $tmp 'Cove'
      [void](New-Item -ItemType Directory -Force -Path (Join-Path $out 'data'))
      foreach ($f in $AppFiles) { Copy-Item -LiteralPath (Join-Path $App $f) -Destination $out -Force }
      [IO.File]::WriteAllText((Join-Path $out 'data/preset.json'), [string]$j.preset, $Utf8)
      $zip = Join-Path $App 'Cove-share.zip'
      Compress-Archive -Path $out -DestinationPath $zip -Force
      Json $res @{ path = $zip }
    }
    default { Json $res @{ error = 'unknown' } 404 }
  }
}

while ($listener.IsListening) {
  $task = $listener.GetContextAsync()
  $swept = Get-Date
  while (-not $task.Wait($(if ($tray -and $tray.Visible) { 40 } else { 300 }))) {
    if ($bye) { Watch-Tray }
    try {
    if (((Get-Date) - $swept).TotalMilliseconds -gt 1500) { Sweep; Watch-Tray; $swept = Get-Date }   # listing processes is slow: not every 300 ms
    if ($tray -and $tray.Visible) { [System.Windows.Forms.Application]::DoEvents() }   # lets the tray icon answer clicks
    if ($front) {   # the game's window has appeared: put it in front of everything
      try {
        $front.Refresh()
        if ($front.HasExited -or (Get-Date) -gt $frontUntil) { $front = $null }
        elseif ($HasWin -and $front.MainWindowHandle -ne [IntPtr]::Zero) { [CoveWin]::Front($front.MainWindowHandle); $front = $null }
      } catch { $front = $null }
    }
    if ($quitAt -and (Get-Date) -gt $quitAt) {
      if ($trayClose) { $quitAt = $null; $coveWin = [IntPtr]::Zero; Show-Tray } else { Leave; $listener.Stop(); exit }   # closed, but asked to wait by the clock
    }
    if (-not ($tray -and $tray.Visible) -and $running.Count -eq 0 -and ((Get-Date) - $lastSeen).TotalMinutes -gt 10 -and -not ($HasWin -and [CoveWin]::Find() -ne [IntPtr]::Zero)) { Leave; $listener.Stop(); exit }   # nobody left: the window is gone
    } catch {}   # one bad moment in the background work must not take Cove down
  }
  $ctx = $task.Result
  $lastSeen = Get-Date
  if ($ctx.Request.Url.AbsolutePath -ne '/api/quit') { $quitAt = $null }
  try { Handle $ctx } catch {
    try { Json $ctx.Response @{ error = $_.Exception.Message } 500 } catch {}
  }
  if ($restart) {   # an update was installed: hand over to the new helper
    Leave; $listener.Stop(); $listener.Close()
    Start-Helper ' -NoBrowser'
    exit
  }
}
