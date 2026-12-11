package com.quife.abrboost;

import de.robv.android.xposed.IXposedHookLoadPackage;
import de.robv.android.xposed.XC_MethodHook;
import de.robv.android.xposed.XposedBridge;
import de.robv.android.xposed.callbacks.XC_LoadPackage.LoadPackageParam;

import java.lang.reflect.Method;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Raise auto-brightness only in the low end.
 *
 * Calibrated 2026-12-11: user's comfortable brightness in a fully dark room
 * is setting 8/255 -> actual output 0.0275. So the floor is 0.0275.
 *
 * v >= 0.12  -> untouched
 * v <  0.12  -> max(v, 0.0275)
 */
public class Main implements IXposedHookLoadPackage {

    private static final String TAG = "[ABRB] ";
    private static final float FLOOR = 0.0275f;
    private static final float KNEE = 0.12f;

    private static final AtomicInteger LOGGED = new AtomicInteger(0);

    @Override
    public void handleLoadPackage(LoadPackageParam lpparam) throws Throwable {
        if (!"android".equals(lpparam.packageName)) {
            return;
        }
        try {
            Class<?> cls = Class.forName(
                    "com.android.server.display.AutomaticBrightnessController",
                    false, lpparam.classLoader);
            int hooked = 0;
            for (Method m : cls.getDeclaredMethods()) {
                if (!"getAutomaticScreenBrightness".equals(m.getName())) continue;
                if (m.getReturnType() != float.class) continue;
                XposedBridge.hookMethod(m, new XC_MethodHook() {
                    @Override
                    protected void afterHookedMethod(MethodHookParam param) {
                        Object r = param.getResult();
                        if (!(r instanceof Float)) return;
                        float v = (Float) r;
                        if (Float.isNaN(v)) return;
                        float out = boost(v);
                        if (out != v) {
                            param.setResult(out);
                            if (LOGGED.getAndIncrement() < 12) {
                                XposedBridge.log(TAG + "brightness " + v + " -> " + out);
                            }
                        }
                    }
                });
                hooked++;
            }
            XposedBridge.log(TAG + "hooked methods: " + hooked);
        } catch (Throwable t) {
            XposedBridge.log(TAG + "hook failed: " + t);
        }
    }

    static float boost(float v) {
        if (v <= 0.0005f) return v;   // screen off / invalid
        if (v >= KNEE) return v;      // normal range untouched
        return v < FLOOR ? FLOOR : v;
    }
}
