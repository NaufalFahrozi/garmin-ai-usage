# Riset: data usage/limit AI dari T3 Code

Dicek langsung di laptop pemilik repo pada 14 Des 2026, T3 Code Nightly `0.1.17-nightly.20261212.6120`, server lokal `http://127.0.0.1:3773`. Semua token/secret disensor, dan **semua angka usage di dokumen ini angka contoh**, bukan data asli. Konfigurasi T3 nggak diubah sama sekali; token yang dipakai untuk tes berumur 5 menit, scope `orchestration:read`, dan langsung di-revoke.

## TL;DR

- T3 punya angka limit untuk **Claude** dan **Antigravity (Gemini)**. Provider lain di laptop ini mati.
- Cara paling gampang: baca file cache `~/.t3/caches/claudeAgent.json` dan `antigravity.json`, field `usageLimits`. Nggak butuh token.
- Cara "resmi"-nya (yang dipakai halaman Usage T3): RPC WebSocket `server.getConfig` / `server.refreshProviders`. Balasan `getConfig` **~897 KB**, jadi jam jangan pernah baca itu langsung.
- **Belum ada** endpoint HTTP atau MCP tool resmi untuk usage di T3 (PR #28212 dan penggantinya #31644 dua-duanya ditutup tanpa merge).
- Angka Antigravity **beneran bergerak**: tadinya 0%/0%, lalu naik beberapa persen begitu Gemini dipakai.

## 1. Provider dan field yang tersedia

Bentuk `usageLimits` (sama di cache dan di respons RPC):

```ts
{
  checkedAt: string,               // ISO, kapan T3 terakhir ngecek
  windows: Array<{
    id: string, kind: "session" | "weekly", label: string,
    usedPercent: number,           // 0..100
    resetsAt?: string,             // ISO, bisa nggak ada
    windowDurationMins: number     // 300 = 5 jam, 10080 = 7 hari
  }>,
  resetCredits?: {...},            // khusus Claude
  unavailable?: { reason: "unsupported" | "probeFailed" | ... }
}
```

| Provider (instanceId) | Window | Reset time | Catatan |
|---|---|---|---|
| Claude (`claudeAgent`) | `five_hour` (Session), `seven_day` (Weekly) | ada dua-duanya | plus `resetCredits` (jumlah "Full reset" yang bisa dipakai + kedaluwarsanya). T3 mengambilnya dari `api.anthropic.com/api/oauth/usage` pakai login Claude Code. |
| Antigravity (`antigravity`) | `gemini-5h`, `gemini-weekly`, `3p-5h` ("Claude and GPT session"), `3p-weekly` | ada untuk window Gemini, **nggak ada** untuk window 3p | Angkanya ada, bukan kosong. |
| OpenCode | – | – | `unavailable.reason = "unsupported"` (dan provider-nya mati). |
| Codex, Cursor, Kiro, Muse, Pi, fx, Copilot | – | – | provider mati, `usageLimits` null/nggak ada. |

### Soal Gemini yang "kosong" di widget HP

Thread T3 "Android Widget Missing Gemini Usage Limits" menyimpulkan widget mobile T3 cuma menampilkan Codex dan Claude (daftar provider di-hardcode), jadi Antigravity nggak muncul di widget HP walaupun datanya ada di app. Status di GitHub (dicek 14 Des 2026): PR [pingdotgg/t3code#50195](https://github.com/pingdotgg/t3code/pull/50195) "show all limit-reporting providers in the usage widget" masih **open**; issue #40060 (versi iOS) **closed**. Klaim soal nama file yang di-hardcode berasal dari thread itu dan belum saya cek di kode. Untuk proyek ini nggak masalah, karena kita baca datanya langsung dari T3 di laptop.

### Tes: apakah angka Antigravity bergerak?

Tiga kali baca dalam ~20 menit: dua bacaan pertama Gemini sesi & mingguan sama-sama 0%; setelah dua thread Gemini (Antigravity) mulai kerja, bacaan ketiga naik jadi beberapa persen di dua window itu, sementara angka Claude ikut naik sesuai pemakaian. Jadi probe Antigravity di T3 memang jalan; 0% di awal itu karena Gemini belum dipakai minggu itu. Window `3p-*` tetap 0% karena belum ada pemakaian Claude/GPT lewat Antigravity.

Catatan: `refreshProviders {limitsOnly:true}` langsung memperbarui `checkedAt` Claude, tapi Antigravity kadang nggak (T3 kelihatannya membatasi seberapa sering probe Antigravity jalan). Makanya watch menilai "basi" dari umur snapshot, dan `k` (waktu cek) tetap ikut dikirim per provider. Pusher menangani ini dengan backoff per provider (jeda digandakan sampai 30 menit selama `checkedAt` nggak maju), bukan refresh penuh tiap 3 menit.

Dicek di bundle server T3 terpasang (Nightly 15 Des 2026, `server.asar`): handler `server.refreshProviders` dengan `limitsOnly:true` menjalankan `refreshUsageLimits(instanceId, {fresh})` dan **hanya kalau `instanceId` kosong** ikut menjalankan refresh status semua provider. Jadi `limitsOnly` + `instanceId` per provider lebih ringan daripada `limitsOnly` saja. `fresh:true` (dipakai tombol refresh manual di UI T3) sengaja nggak dipakai pusher supaya throttle probe T3 tetap dihormati. Kalau T3 versi lain menolak payload ber-`instanceId`, pusher jatuh ke `{limitsOnly:true}` global satu kali.

## 2. Ukuran dan bentuk JSON

| Sumber | Ukuran |
|---|---|
| `server.getConfig` (respons penuh) | 897.514 byte, ~98% isinya daftar model/skill Claude |
| `~/.t3/caches/claudeAgent.json` | ~139 KB |
| `~/.t3/caches/antigravity.json` | ~6,5 KB |
| blok `usageLimits` saja | ~300–700 byte per provider |
| snapshot ringkas dari `pusher/` | **~160 byte** |

Contoh `usageLimits` (bentuk asli, angka contoh; field `auth` di file cache berisi email & workspaceId dan sengaja nggak disalin):

```json
{
  "checkedAt": "2026-12-14T12:25:53.680Z",
  "windows": [
    {"id": "five_hour", "kind": "session", "label": "Session", "usedPercent": 42,
     "resetsAt": "2026-12-14T17:10:00.843Z", "windowDurationMins": 300},
    {"id": "seven_day", "kind": "weekly", "label": "Weekly", "usedPercent": 63,
     "resetsAt": "2026-12-18T00:00:00.843Z", "windowDurationMins": 10080}
  ],
  "resetCredits": {
    "availableCount": 1, "nextExpiresAt": "2026-12-20T00:00:00.000Z",
    "nextCreditId": "<credit-id>",
    "options": [{"creditId": "<credit-id>", "label": "Full reset",
      "description": "Refills your 5-hour and weekly limits.",
      "availableCount": 1, "expiresAt": "2026-12-20T00:00:00.000Z"}]
  }
}
```

```json
{
  "checkedAt": "2026-12-14T12:22:30.692Z",
  "windows": [
    {"id": "gemini-5h", "kind": "session", "label": "Session", "usedPercent": 12,
     "resetsAt": "2026-12-14T17:22:37.000Z", "windowDurationMins": 300},
    {"id": "gemini-weekly", "kind": "weekly", "label": "Weekly", "usedPercent": 5,
     "resetsAt": "2026-12-21T10:39:26.000Z", "windowDurationMins": 10080},
    {"id": "3p-5h", "kind": "session", "label": "Claude and GPT session", "usedPercent": 0, "windowDurationMins": 300},
    {"id": "3p-weekly", "kind": "weekly", "label": "Claude and GPT weekly", "usedPercent": 0, "windowDurationMins": 10080}
  ]
}
```

Snapshot ringkas (format `v:1`, semua waktu detik Unix UTC, reset `0` = nggak diketahui, persen `-1` = nggak ada):

```json
{"v":1,"t":1797252106,
 "c":{"k":1797252086,"s":[42,1797260206],"w":[63,1797529306],"r":1},
 "g":{"k":1797252066,"s":[12,1797268306],"w":[5,1797770506],"o":[0,0]}}
```

`t` = waktu cek T3 terbaru di antara provider (bukan waktu kirim, supaya data dari T3 yang sudah mati tetap kelihatan basi di jam), `k` = T3 terakhir ngecek provider itu, `s`/`w` = [persen, reset] sesi 5 jam / mingguan, `r` = sisa reset credit Claude, `o` = persen window Claude/GPT lewat Antigravity.

## 3. Cara mengambil data dari T3

### a. File cache (dipakai pusher, tanpa token)

`~/.t3/caches/<instanceId>.json` → `.usageLimits`. T3 menulis ulang file ini tiap kali selesai ngecek. Kekurangannya: T3 cuma ngecek ulang berkala selama ada client aktif (app T3 terbuka), jadi bisa basi; lihat `checkedAt`.

### b. WebSocket RPC (protokol Effect RPC, sudah dites)

1. Ambil origin dari `~/.t3/userdata/server-runtime.json` (`origin`, mis. `http://127.0.0.1:3773`).
2. Token: `t3 auth session issue --scope orchestration:read --ttl 5m --label ... --json` → `{sessionId, token, ...}`. CLI `t3` nggak ada di PATH bash; launcher-nya `~/.t3/bin/t3.cmd`.
3. Konek `ws://127.0.0.1:3773/ws?orchestrationProtocol=2` dengan header `Authorization: Bearer <token>`.
4. Kirim satu baris JSON per request:
   `{"_tag":"Request","id":"0","tag":"server.getConfig","payload":{},"headers":[]}`
   Balasan: `{"_tag":"Exit","requestId":"0","exit":{"_tag":"Success","value":{...}}}`.
5. `t3 auth session revoke <sessionId>`.

| Method | Payload | Waktu | Hasil |
|---|---|---|---|
| `server.getConfig` | `{}` | ~50 ms | snapshot memori, `providers[].usageLimits` |
| `server.refreshProviders` | `{"limitsOnly":true}` (opsional `instanceId`, `fresh`) | ~0,9–2,7 dtk | cek ulang limit saja, balas `{providers:[]}` |
| `server.refreshProviders` | `{"limitsOnly":true,"instanceId":"antigravity"}` | sama | cek ulang limit **satu provider** saja |
| `server.refreshProviders` | `{}` | puluhan detik | cek ulang semua provider (yang dipakai halaman Usage) |
| `server.getUsageSummary` | `{sinceDay, untilDay, timeZone, ...}` | – | token & biaya per hari/model; **butuh scope `diagnostics:read`**, gagal kalau cuma `orchestration:read` |

Script komunitas [ryoppippi/t3-limits](https://github.com/ryoppippi/t3-limits) memakai cara yang sama (Nushell + websocat).

## 4. Endpoint/MCP resmi?

- **HTTP:** nggak ada. Route HTTP milik server T3 sendiri cuma `/health`, `/api/attachments/upload`, `/api/hooks`, `/api/devices/*`, `/.well-known/t3/*`. Route `/api/experimental/usage/limits` yang muncul di bundle itu milik server OpenCode yang ikut dibundel, bukan T3.
- **MCP:** nggak ada tool usage di build terpasang. [PR #28212](https://github.com/pingdotgg/t3code/pull/28212) (MCP usage-limits tool) ditutup 10 Nov 2026 sebagai duplikat [#31644](https://github.com/pingdotgg/t3code/pull/31644), yang juga ditutup 12 Nov 2026 karena konflik dengan `main`. Belum ada pengganti yang di-merge.
- PR terkait usage yang masih open (14 Des 2026): #50195 (widget mobile tampilkan semua provider), #53530 & #52205 (urutan/dedup limit Antigravity), #50246 (kuota Antigravity & kartu akun), #55230, #50515.

## 5. Arsitektur yang dipilih

```
T3 Code (laptop) ──cache/WS──> pusher/push.mjs ──PUT (Bearer PUSH_SECRET)──> endpoint/ (Vercel + Upstash Redis)
                                     tiap 5 mnt                                          │
                                                                  GET + Bearer READ_TOKEN │
                                    Forerunner 165 (background tiap 5 mnt, via HP) <──────┘
```

Alasan: jam nggak bisa bicara ke laptop langsung, `makeWebRequest` lewat HP **wajib HTTPS** (di simulator fr165 request `http://` ditolak dengan kode `-1001 SECURE_CONNECTION_REQUIRED`), dan memori background/glance cuma 64 KB, jadi payload harus kecil. Detail endpoint ada di `endpoint/README.md` (thread terpisah).
