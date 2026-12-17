import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;

//! Unit test perkiraan setelah reset di Store (jalankan: node watch/test.mjs).
(:test)
function test_store_estimate(logger as Logger) as Boolean {
    var now = Time.now().value();
    var passed = [42, now - 5];
    var future = [42, now + 600];
    var unknown = [42, 0];
    var none = [-1, now - 5];
    logger.debug("passed=" + Store.pctText(passed) + " future=" + Store.pctText(future));
    return Store.pct(passed) == 0 && Store.isEst(passed) && Store.pctText(passed).equals("~100%")
        && Store.pct(future) == 42 && !Store.isEst(future) && Store.pctText(future).equals("58%")
        && !Store.isEst(unknown) && Store.pct(unknown) == 42
        && Store.pct(none) == -1 && !Store.isEst(none) && Store.pctText(none).equals("--");
}
