# WIP 10bz (کار نیمه‌تمام، ۳ دی ۱۴۰۵) — هنوز روی main نیست، بیلد نشده

## یافته‌ها
- بیلد ۲۷۴ (۴٫۸، GL) و ۲۷۶ (۴٫۸، Vulkan) روی ALI-NX1 / Adreno 710 / Android 15 باز نشدند. بیلد ۲۷۲ (۴٫۳) اجرا شد.
- GL گوشی: مرگ در اولین فریم سه‌بعدی (بعد از «ui and player»؛ آخرین خط tex mehrabad_glass که در همان فریم است). خط «copy shader link error before boot: yes».
- Vulkan گوشی: مرگ بعد از «landmarks» (Streamer._ready/Places.build)، خطای multimesh->mesh.is_null.
- محلی: Xvfb و gdb از deb استخراج شد (/tmp/xv). بازی با ۴٫۸ و llvmpipe (GL) کامل بالا آمد. lavapipe (Vulkan) با هر Sky، حتی پروژهٔ خالی، SIGILL می‌دهد؛ مشکل lavapipe است نه بازی. gdb در این sandbox اجرا نمی‌شود.
- فرضیه: آسمان (پاس sky/radiance) یا copy shader در GLES3 گودو ۴٫۸ روی درایور Adreno 710.

## تغییرات این شاخه
- project.godot: برگشت به gl_compatibility (main الان rendering_method="mobile" دارد؛ این را برمی‌گرداند).
- boot_trace.gd: RENDER_BUILD r5، کلیدهای جدید skybg، scale، shadow.
- main.gd: مارک «first 3D frame drawn»؛ skybg = بدون آسمان در رندرر، گنبد بافت‌دار panorama؛ shadow خاموش‌شدنی.
- day_night.gd: DayNight.dome_mat و شرط shadow.
- city.gd و boot_trace مارک renderer قبلاً روی main است.

## قدم بعد
1. smoke محلی با ۴٫۸ (اجرا نشده بعد از این تغییرات)، سپس ادغام در main و یک بیلد.
2. صاحب پروژه بازی را ۳ تا ۴ بار باز کند؛ اولین اجرا همه چیز روشن، اگر مرد اجرای بعد همه خاموش، بعد یکی‌یکی روشن می‌شود. عکس صفحهٔ لودینگ هر اجرا.
3. اگر با همه خاموش هم نشد: صاحب پروژه گفته به ۴٫۳ برگردیم (CI و config/features، مثل کامیت 6123914).
