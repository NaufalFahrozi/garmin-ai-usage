import Toybox.Lang;

//! Config default yang AMAN untuk repo publik: server lokal simulator, tanpa token.
//! `node watch/build.mjs` membuat watch/source-local/Config.mc (di-gitignore) dari watch/.env
//! dan memakainya sebagai ganti file ini. App sideload nggak punya halaman setelan di
//! Garmin Connect, jadi URL dan token ikut dikompilasi.
(:background :glance)
module Config {
    const SNAPSHOT_URL = "http://127.0.0.1:8787/api/usage";
    const READ_TOKEN = "";
}
