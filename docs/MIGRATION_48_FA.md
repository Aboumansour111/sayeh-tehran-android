# انتقال به Godot 4.8 (شاخهٔ godot-4.8) و مرحلهٔ H

main روی Godot 4.3 می‌ماند تا صاحب پروژه اجرای 4.8 را روی گوشی تأیید کند. Issue پیگیری: «Migration to Godot 4.8 + Stage H».

## وضعیت پایه (از API، ۵ دی ۱۴۰۵)
- main: HEAD ‏21b8486 (مستندات)، آخرین کد سبز 8147f3e، ران ۳۵۷، Godot 4.3، APK حدود ۸۳٫۷ مگ.
- Godot 4.8-stable رسمی منتشر شده (۱۹ آذر ۱۴۰۵): https://github.com/godotengine/godot/releases/tag/4.8-stable
  - Godot_v4.8-stable_linux.x86_64.zip — sha256 ‏df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893
  - Godot_v4.8-stable_export_templates.tpz — sha256 ‏b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78
  - (SHA512-SUMS.txt همان انتشار؛ CI هر دو sha256 را چک می‌کند.)

## تغییرات 4.4 تا 4.8 که به این پروژه مربوط است
| تغییر | چه چیزی از ما | اقدام | منبع |
|---|---|---|---|
| خطای CopyShaderGLES3 Program linking failed روی Adreno 710 از 4.6.1 (باز، بدون پاسخ) | رندرر GL Compatibility روی گوشی مالک (Adreno 710) | کاوشی P1 نشان می‌دهد موتور خالی هم کرش می‌کند یا نه | https://github.com/godotengine/godot/issues/116744 |
| شیدر copy در 4.8 حالت‌های تازه دارد (lens distortion، linear→sRGB، exposure) | هر بلیت/کپی 3D به صفحه | با P1 مرحلهٔ ۱۲ (render scale) و ۱۳ (tonemap) جدا دیده می‌شود | drivers/gles3/shaders/effects/copy.glsl (مقایسهٔ 4.3-stable و 4.8-stable) |
| کرش اجرای پروژهٔ خالی روی Android 7 arm32 در 4.7 | فقط arm32؛ ما arm64 و Android 15 هستیم | مربوط نیست (ثبت برای کامل بودن) | https://github.com/godotengine/godot/issues/120476 |
| export اندروید 4.8: minSdk 21→24، targetSdk 34→36، اکتیویتی اصلی exported=false با activity-alias لانچر، assets.sparsepck | export_presets.cfg (همان کلیدها کار می‌کنند)؛ میان‌بر قدیمی روی صفحه | از کشوی برنامه‌ها باز شود؛ شناسهٔ بستهٔ کاوشی جداست | لاگ و APK ران ۲۷۱ (docs/WIP_10bw_FA.md) |
| physics interpolation سه‌بعدی از 4.4 | H2-ب (۳۰ تیک) | فقط بعد از تأیید 4.8 | یادداشت انتشار 4.4 |
| فایل‌های .uid (از 4.4) | CI می‌سازد؛ کامیت نمی‌شوند تا مالک بگوید | سؤال باز | یادداشت انتشار 4.4 |

## نتیجهٔ گوشی تا امروز (از docs/PHONE_TESTS.md)
- ۲۷۱ (4.8): همان لحظه بسته شد. ۲۷۴ (4.8 GL): «copy shader link error: yes»، مرگ روی بافت شیشهٔ مهرآباد. ۲۷۶ (4.8 Vulkan Mobile): باز نشد. ۲۷۷ (4.8 GL، همهٔ کلیدهای رندر خاموش): باز نشد، آخرین مرحله «ui and player»، پیش از اولین فریم سه‌بعدی، این بار بدون خطای copy shader.
- ۲۷۲ و ۲۷۸ و بعدی (4.3): اجرا می‌شوند.

## فرضیه‌ها (تأیید گوشی ندارند)
- الف: یک شیدر صحنهٔ سه‌بعدی در GLES3 گودو 4.8 روی درایور Adreno 710 (V@0615.98) لینک/اجرا نمی‌شود — حدود ۵۰٪ (۲۷۷ با همهٔ کلیدها خاموش در اولین فریم سه‌بعدی مرد).
- ب: issue ‏#116744 (CopyShaderGLES3) — حدود ۲۵٪ (در ۲۷۴ دیده شد، در ۲۷۷ نه).
- ج: تغییر launcher/SDK در export — حدود ۱۰٪ (مرگ بعد از اجرای اسکریپت‌ها بود، پس اپ باز می‌شود).
- د: autoload/اسکریپت — حدود ۵٪ (smoke روی 4.8 سبز بود).
- ه: حافظه — حدود ۵٪ (۱۰۰ MB و gpu ‏۲۹۱ MB هنگام مرگ).

## کاوشی‌ها (شاخهٔ godot-4.8، یک ران با matrix)
| APK | بسته | محتوا |
|---|---|---|
| P1 (آیکون قرمز) | ir.sayeh.tehran.g48p1 | پروژهٔ تقریباً خالی؛ ۱۳ مرحله، هر کدام ۲۰ فریم: متن، مکعب بی‌نور، نور، بافت، multimesh، شیدر سفارشی، شیشهٔ شفاف، سایه، مه، آسمان، MSAA، مقیاس رندر، tonemap |
| P2 (آبی) | ir.sayeh.tehran.g48p2 | بازی کامل، همهٔ کلیدهای رندر همیشه خاموش |
| P3 (سبز) | ir.sayeh.tehran.g48p3 | بازی کامل + ggx_samples.mobile=4 و specular occlusion خاموش (از wip-10bw) |
| P4 (بنفش) | ir.sayeh.tehran.g48p4 | بازی کامل با پیش‌فرض‌های 4.8 |
نام نمایشی «سایه‌ها 4.8 Pn»؛ ذخیرهٔ اصلی دست نمی‌خورد. بعد از کرش، اجرای بعدی آخرین مرحله را درشت نشان می‌دهد.

## کارها
- [x] مرحلهٔ ۰: وضعیت پایه، انتشار رسمی و checksum، جدول تغییرات
- [x] مرحلهٔ ۱: شاخهٔ godot-4.8، workflow با نسخه از متغیر (main همان 4.3)، شناسهٔ بستهٔ جدا
- [x] مرحلهٔ ۲: ران ۳۶۰ سبز (6ba7d98، https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51954661530). حجم APK: P1 ‏۲۷٫۶ مگ، P2 ‏۸۶٫۴، P3 ‏۸۶٫۳، P4 ‏۸۶٫۳ مگ؛ SMOKE OK در P2..P4 روی 4.8 (نسبی، نه گوشی). ران‌های ۳۵۸ (فونت ImageMagick) و ۳۵۹ (SMOKE RELEASECFG چون شناسهٔ بسته پیش از اسموک عوض شد) شکست خوردند و اصلاح شدند.
- نتیجهٔ گوشی P1 (۵ دی، ALI-NX1، Adreno 710، GLES 3.2 V@0615.98): اجرا شد، همهٔ ۱۳ مرحله «ALL OK» (آسمان، سایه، MSAA، مقیاس رندر، tonemap، شیدر سفارشی، شیشه). پس موتور و export خالی 4.8 روی این گوشی سالم است؛ فرضیه‌های ب (CopyShader در شروع) و ج (launcher/SDK) تقریباً رد شدند. مقصر چیزی در محتوای بازی است.
- نتیجهٔ گوشی P2، P3، P4: هر سه بسته شدند، همه با آخرین مرحلهٔ «tex mehrabad_glass_base.png» (حدود ۴٫۲ ثانیه، ۱۱۱ MB، gpu ‏۲۸۳ MB) بعد از «ui and player»، یعنی در اولین فریم‌های سه‌بعدی بازی. در لاگ P3 و P4: «CopyShaderGLES3: Program linking failed». P2 (همه‌چیز خاموش) هم مرد، پس کلیدهای رندر و تنظیمات wip-10bw بی‌اثرند.
- [x] دورهٔ ۲: P5 (3d1bef5، ران ۳۶۱ سبز، https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51957755014، APK ‏۸۶٫۴ مگ): مواد خود بازی یکی‌یکی (۹ شیدر سفارشی، آدم اسکلت‌دار، ذرات CPU، billboard/rim، clearcoat، ترمینال مهرآباد، ماشین، ۸ چراغ نقطه‌ای، سایه). user://p5_trace.txt.
- [ ] نتیجهٔ گوشی P5 — منتظر صاحب پروژه. این آخرین دورهٔ کاوشی مجاز است؛ اگر P5 کامل اجرا شد و مقصر پیدا نشد، توقف و گزارش.
- [ ] مرحلهٔ ۳: رفع علت بر اساس P1 تا P4
- [ ] مرحلهٔ ۴: بیلد کامل 4.8، بنچ در برابر ران ۳۵۷، تأیید مالک، merge
- [ ] مرحلهٔ ۵: H2-ب، H4 تا H10، مستندات
