import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;

//! Request snapshot ke endpoint dan simpan hasilnya. Dipakai background service dan app penuh.
(:background)
module Fetch {
    const ERR_NO_URL = -9001;       // kode lokal: Config.SNAPSHOT_URL kosong
    const ERR_BAD_PAYLOAD = -9002;  // kode lokal: HTTP 200 tapi bukan snapshot (nggak ada "v")

    function request(callback as Method(responseCode as Number, data as Dictionary or String or Null) as Void) as Void {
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
