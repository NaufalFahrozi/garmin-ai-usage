#!/usr/bin/env node
// Sideload watch/bin/T3Gauge.prg ke jam lewat MTP (Windows). Jam seperti fr165 tampil sebagai
// perangkat portabel, bukan drive, jadi nggak bisa disalin pakai path biasa.
//
//   node watch/install.mjs                    # salin prg yang sudah ada
//   node watch/install.mjs --build            # build dulu (watch/build.mjs), lalu salin
//   node watch/install.mjs --device "<nama>"  # awalan nama perangkat di This PC (default: Forerunner)
//   node watch/install.mjs --prg <path>       # salin T3Gauge.prg dari lokasi lain
//   node watch/install.mjs --caliber|--halo   # pasang watch face Caliber (T3GaugeCaliber.prg) / Halo (T3GaugeHalo.prg)
//                                             # (alias lama: --face / --hairline)
//
// Timpa file lama: CopyHere ke perangkat MTP nggak bisa diandalkan mengikuti flag "yes to all"
// (bisa muncul dialog), dan InvokeVerb('delete') selalu minta konfirmasi. Jadi T3Gauge.prg lama
// dihapus dulu lewat IFileOperation (API shell dengan flag tanpa UI), baru yang baru disalin.
// Hanya file bernama T3Gauge.prg di GARMIN/Apps yang pernah dihapus, plus AiUsage.prg: nama file
// app ini sebelum berganti nama jadi T3 Gauge. UUID-nya sama, jadi kalau dua-duanya ada di jam,
// app yang sama terpasang dobel.

import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const HERE = dirname(fileURLToPath(import.meta.url));
const IS_CALIBER = process.argv.includes('--caliber') || process.argv.includes('--face');
const IS_HALO = process.argv.includes('--halo') || process.argv.includes('--hairline');
const FACE_FLAG = IS_CALIBER ? '--caliber' : (IS_HALO ? '--halo' : '');
const FACE_MODE = FACE_FLAG !== '';
const APP_FILE = { '--caliber': 'T3GaugeCaliber.prg', '--halo': 'T3GaugeHalo.prg' }[FACE_FLAG] ?? 'T3Gauge.prg';
const LEGACY_FILE = { '--caliber': 'T3GaugeFace.prg', '--halo': 'T3GaugeHairline.prg' }[FACE_FLAG] ?? 'AiUsage.prg';

const PS = String.raw`
param([string]$Prg, [string]$Device, [string]$TargetFile, [string]$LegacyFile)
$ErrorActionPreference = 'Stop'

function Fail([int]$code, [string]$msg) {
  [Console]::Error.WriteLine($msg)
  exit $code
}
function Child($item, [string]$name) {
  @($item.GetFolder.Items()) | Where-Object { $_.Name -eq $name } | Select-Object -First 1
}
# Perangkat dicari ulang tiap kali supaya daftar isi folder MTP nggak basi.
function AppsFolder {
  $dir = $script:watch
  foreach ($name in 'Internal Storage', 'GARMIN', 'Apps') {
    $dir = Child $dir $name
    if (-not $dir) { Fail 3 "Folder '$name' nggak ketemu di '$($script:watch.Name)'. Buka kunci jam lalu coba lagi." }
  }
  $dir.GetFolder
}
# Nama tampilan bisa tanpa ekstensi (setelan Explorer), jadi cek juga nama file aslinya.
function AppItems([string[]]$Names = @($TargetFile)) {
  @((AppsFolder).Items()) | Where-Object { (-not $_.IsFolder) -and (($Names -contains $_.Name) -or ($Names -contains $_.ExtendedProperty('System.FileName'))) }
}
$replace = @($TargetFile, $LegacyFile) | Where-Object { $_ }

$pc = (New-Object -ComObject Shell.Application).NameSpace(17)
$found = @(@($pc.Items()) | Where-Object { $_.Name.StartsWith($Device, [StringComparison]::OrdinalIgnoreCase) })
if ($found.Count -eq 0) {
  Fail 2 "Jam '$Device' nggak terdeteksi: colok jam via USB, buka kunci, tunggu muncul di Explorer, lalu coba lagi (tutup Garmin Express kalau terbuka)."
}
if ($found.Count -gt 1) {
  Fail 2 "Ada lebih dari satu perangkat berawalan '$Device': $(($found | ForEach-Object { $_.Name }) -join ', '). Pilih pakai --device."
}
$watch = $found[0]

$old = @(AppItems $replace)
if ($old.Count -gt 0) {
  Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class ShellDelete {
  [ComImport, Guid("947aab5f-0a5c-4c13-b4d6-4bf7836fc9f8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IFileOperation {
    // Urutan harus sama dengan vtable; method yang nggak dipakai cuma pengisi slot.
    void Advise(); void Unadvise();
    void SetOperationFlags(uint flags);
    void SetProgressMessage(); void SetProgressDialog(); void SetProperties(); void SetOwnerWindow();
    void ApplyPropertiesToItem(); void ApplyPropertiesToItems(); void RenameItem(); void RenameItems();
    void MoveItem(); void MoveItems(); void CopyItem(); void CopyItems();
    void DeleteItem(IntPtr item, IntPtr sink);
    void DeleteItems(); void NewItem();
    void PerformOperations();
  }

  [DllImport("shell32.dll", PreserveSig = false)]
  static extern void SHGetIDListFromObject([MarshalAs(UnmanagedType.IUnknown)] object source, out IntPtr pidl);
  [DllImport("shell32.dll", PreserveSig = false)]
  static extern void SHCreateItemFromIDList(IntPtr pidl, ref Guid riid, out IntPtr item);

  public static void Delete(object folderItem) {
    IntPtr pidl = IntPtr.Zero, item = IntPtr.Zero;
    try {
      SHGetIDListFromObject(folderItem, out pidl);
      Guid shellItem = new Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe");
      SHCreateItemFromIDList(pidl, ref shellItem, out item);
      var op = (IFileOperation)Activator.CreateInstance(
        Type.GetTypeFromCLSID(new Guid("3ad05575-8857-4850-9277-11b85bdb8e09")));
      op.SetOperationFlags(0x414); // FOF_SILENT | FOF_NOCONFIRMATION | FOF_NOERRORUI
      op.DeleteItem(item, IntPtr.Zero);
      op.PerformOperations();
    } finally {
      if (item != IntPtr.Zero) Marshal.Release(item);
      if (pidl != IntPtr.Zero) Marshal.FreeCoTaskMem(pidl);
    }
  }
}
'@
  foreach ($item in $old) { [ShellDelete]::Delete($item) }
  $deadline = (Get-Date).AddSeconds(15)
  while (@(AppItems $replace).Count -gt 0) {
    if ((Get-Date) -gt $deadline) { Fail 4 "$($replace -join ' / ') lama di jam nggak bisa dihapus; hapus manual di Explorer lalu coba lagi." }
    Start-Sleep -Milliseconds 500
  }
  Write-Output "$(($old | ForEach-Object { $_.Name }) -join ', ') lama dihapus dari jam."
}

# CopyHere asinkron dan ikut mati kalau proses ini keluar, jadi tunggu sampai ukurannya cocok.
# 0x414 = FOF_SILENT | FOF_NOCONFIRMATION | FOF_NOERRORUI.
$size = (Get-Item -LiteralPath $Prg).Length
(AppsFolder).CopyHere($Prg, 0x414)
$deadline = (Get-Date).AddSeconds(60)
$seen = $null
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Seconds 1
  $item = @(AppItems) | Select-Object -First 1
  if (-not $item) { continue }
  $seen = $item.ExtendedProperty('System.Size')
  if ($null -eq $seen) {
    Start-Sleep -Seconds 5
    Write-Output "Tersalin ke '$($watch.Name)' (ukuran di jam nggak bisa dicek)."
    exit 0
  }
  if ([long]$seen -eq $size) {
    Write-Output "Tersalin ke '$($watch.Name)': $TargetFile, $size byte (ukuran cocok)."
    exit 0
  }
}
if ($null -eq $seen) { Fail 4 "Gagal: $TargetFile belum muncul di jam setelah 60 detik." }
Fail 4 "Gagal: ukuran di jam $seen byte, seharusnya $size byte. Coba lagi."
`;

let args;
try {
  ({ values: args } = parseArgs({
    options: {
      build: { type: 'boolean' },
      caliber: { type: 'boolean' },
      halo: { type: 'boolean' },
      face: { type: 'boolean' },
      hairline: { type: 'boolean' },
      device: { type: 'string' },
      prg: { type: 'string' },
      help: { type: 'boolean', short: 'h' },
    },
  }));
} catch (e) {
  fail(`${e.message}\nPakai: node watch/install.mjs [--caliber|--halo] [--build] [--device "<nama>"] [--prg <path>]`);
}

if (args.help) {
  console.log('Pakai: node watch/install.mjs [--caliber|--halo] [--build] [--device "<nama>"] [--prg <path>]');
  console.log('  --caliber         Pasang watch face Caliber (bin/T3GaugeCaliber.prg; alias: --face)');
  console.log('  --halo            Pasang watch face Halo (bin/T3GaugeHalo.prg; alias: --hairline)');
  console.log('  --build           Build watch/bin/T3Gauge.prg dulu (watch/build.mjs) lalu salin ke jam');
  console.log('  --device "<nama>" Awalan nama perangkat di This PC (default: Forerunner)');
  console.log('  --prg <path>      Salin T3Gauge.prg dari lokasi lain');
  process.exit(0);
}

if (process.platform !== 'win32') {
  fail(`Skrip ini cuma jalan di Windows. Salin ${APP_FILE} ke GARMIN/Apps di jam secara manual.`);
}
if (args.build && args.prg) fail('Pilih salah satu: --build atau --prg.');
if ((args.caliber || args.face) && (args.halo || args.hairline)) fail('Pilih salah satu: --caliber atau --halo.');

if (args.build) {
  try {
    execFileSync(process.execPath, [join(HERE, 'build.mjs'), ...(FACE_MODE ? [FACE_FLAG] : [])], { stdio: 'inherit' });
  } catch {
    fail('Build gagal; nggak ada yang disalin.');
  }
}

const prg = resolve(args.prg ?? join(HERE, 'bin', APP_FILE));
// Nama di jam ikut nama file sumber; dikunci supaya yang ditimpa selalu app ini.
if (basename(prg).toLowerCase() !== APP_FILE.toLowerCase()) fail(`--prg harus menunjuk file bernama ${APP_FILE}.`);
if (!existsSync(prg) || !statSync(prg).size) {
  fail(`${prg} belum ada (atau kosong). Build dulu: node watch/build.mjs, atau pakai --build.`);
}

const tmp = mkdtempSync(join(tmpdir(), 't3gauge-install-'));
let status = 0;
try {
  const script = join(tmp, 'install.ps1');
  writeFileSync(script, '\uFEFF' + PS, 'utf8');
  execFileSync('powershell.exe', ['-STA', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', script,
    '-Prg', prg, '-Device', args.device || 'Forerunner', '-TargetFile', APP_FILE, '-LegacyFile', LEGACY_FILE], { stdio: 'inherit', timeout: 180_000 });
  console.log('Cabut USB supaya jam memasang app-nya.');
  if (!FACE_MODE) console.log('Jangan bagikan .prg ini: token terkompilasi di dalamnya.');
} catch (e) {
  status = e.status || 1;
  if (e.status === null || e.status === undefined) console.error(`PowerShell gagal: ${e.message}`);
} finally {
  rmSync(tmp, { recursive: true, force: true });
}
process.exit(status);

function fail(msg) {
  console.error(msg);
  process.exit(1);
}
