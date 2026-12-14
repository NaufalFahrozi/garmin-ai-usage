import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Time;

//! Request snapshot ke endpoint dan simpan hasilnya. Dipakai background service (tiap 5 menit),
//! glance (saat tampil, dibatasi GLANCE_MIN_SEC) dan app penuh (saat dibuka + tombol START).
//! Glance boleh makeWebRequest: "Most functionality supported in Widget is still supported when
//! running as a Glance, such as accessing application storage and making web requests"
//! (SDK docs Core_Topics/Glances, https://developer.garmin.com/connect-iq/core-topics/glances/),
//! dan Toybox.Communications tercantum untuk konteks Glance di halaman API-nya.
(:background :glance)
module Fetch {
    const ERR_NO_URL = -9001;       // kode lokal: Config.SNAPSHOT_URL kosong
    const ERR_BAD_PAYLOAD = -9002;  // kode lokal: HTTP 200 tapi bukan snapshot (nggak ada "v")
    const GLANCE_MIN_SEC = 60;      // glance request paling sering tiap 60 dtk (dari percobaan terakhir)
    const APP_MIN_SEC = 10;         // app nggak auto-refresh kalau baru sukses < 10 dtk lalu

    //! Detik sejak waktu yang disimpan di key Storage ("at" = percobaan terakhir, "ok" = sukses terakhir).
    function secondsSince(key as String) as Number {
        var t = Application.Storage.getValue(key);
        return (t instanceof Number) ? Time.now().value() - t : 999999;
    }

    function request(callback as Method(responseCode as Number, data as Dictionary or String or Null) as Void) as Void {
        try {
            Application.Storage.setValue("at", Time.now().value());
        } catch (e) {
        }
        var url = Config.SNAPSHOT_URL;
        if (url.length() == 0) {
            callback.invoke(ERR_NO_URL, null);
            return;
        }
        // Read token lewat header Authorization (didukung endpoint/README.md), bukan query ?t=,
        // supaya token nggak ikut tercatat di log URL.
        var headers = {"Accept" => "application/json"} as Dictionary<String, String>;
        var token = Config.READ_TOKEN;
        if (token.length() > 0) {
            headers.put("Authorization", "Bearer " + token);
        }
        Communications.makeWebRequest(url, null, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => headers,
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, callback);
    }

    //! Simpan snapshot kalau sukses. Kalau gagal, snapshot lama DIBIARKAN dan cuma kode error yang dicatat.
    function persist(responseCode as Number, data as Dictionary or String or Null) as Void {
        try {
            if (responseCode == 200 && data instanceof Dictionary && data.hasKey("v")) {
                Application.Storage.setValue("snap", data as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
                Application.Storage.setValue("ok", Time.now().value());
                if (Application.Storage.getValue("err") != null) {
                    Application.Storage.deleteValue("err");
                }
            } else {
                var code = responseCode == 200 ? ERR_BAD_PAYLOAD : responseCode;
                var prev = Application.Storage.getValue("err");
                if (!(prev instanceof Number) || prev != code) {
                    Application.Storage.setValue("err", code);
                }
            }
        } catch (e) {
            // Storage penuh/gagal: biarkan data lama.
        }
    }
}
