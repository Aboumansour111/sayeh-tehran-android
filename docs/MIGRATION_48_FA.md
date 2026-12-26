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
- نتیجهٔ گوشی P5: اجرا شد، «ALL OK» (هر ۹ شیدر، آدم‌های اسکلت‌دار، ذرات، billboard/rim، clearcoat، ترمینال مهرآباد با مواد بازی، ماشین، چراغ‌ها، سایه).
- **توقف طبق قانون (دو دوره کاوشی، همهٔ نسخه‌های بازی کرش):** هیچ مادهٔ تکی مقصر نیست؛ موتور خالی هم سالم است. باقی‌ماندهٔ مظنون‌ها (تأییدنشده): ساخت مش/بافت در نخ‌های پس‌زمینه (Streamer و WorkerThreadPool) در GLES3 نسخهٔ 4.8 حدود ۳۵٪؛ multimesh بزرگ با custom data یا visibility range در صحنهٔ واقعی حدود ۲۵٪؛ حجم/ترکیب صحنه (تعداد شیدرهای هم‌زمان، حافظهٔ GPU حدود ۲۸۰ MB) حدود ۲۰٪؛ CopyShaderGLES3 (#116744) حدود ۲۰٪.
- پیشنهاد: (الف) main روی 4.3 بماند و H روی 4.3 ادامه یابد (H2-ب بدون interpolation ناشدنی می‌ماند)؛ (ب) فقط با اجازهٔ مالک یک دورهٔ سوم: P6 بازی با ساخت سلول‌ها روی نخ اصلی، P7 بدون multimeshهای خیابان/درخت، P8 فقط زمین و ساختمان‌ها؛ (ج) گزارش باگ به Godot با P1/P5 و لاگ.
- [ ] مرحلهٔ ۳: رفع علت بر اساس P1 تا P4
- [ ] مرحلهٔ ۴: بیلد کامل 4.8، بنچ در برابر ران ۳۵۷، تأیید مالک، merge
- [ ] مرحلهٔ ۵: H2-ب، H4 تا H10، مستندات

## دورهٔ ۳ (مالک گفت روی 4.8 بمانیم)
- ba61ce6، ران ۳۶۲ سبز: https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51959151621 (SMOKE OK همه، APK حدود ۸۶٫۴ مگ).
- P6 (زرد): مدل‌های بزرگ و بافت‌هایشان بدون نخ بارگذاری (load روی نخ اصلی). مظنون اصلی، حدود ۴۵٪: P5 همان مهرآباد را روی نخ اصلی بار کرد و سالم بود.
- P7 (فیروزه‌ای): بدون multimesh و ذرات. P8 (قهوه‌ای): فقط زمین، جاده و ساختمان‌های Streamer. P9 (خاکستری): بدون هیچ شیء سه‌بعدی.
- [ ] نتیجهٔ گوشی P6..P9 — منتظر صاحب پروژه. اگر P6 اجرا شد: اصلاح = بارگذاری بدون نخ (یا load روی نخ اصلی در چند گام) روی 4.8.


## ممیزی اولیهٔ CopyShaderGLES3 (2026-12-26)
- Issue رسمی Godot #116744 دقیقاً Android 15 + Adreno 710 + Compatibility renderer و خطای `CopyShaderGLES3: Program linking failed` را گزارش می‌کند؛ Issue باز است و هنگام بررسی پاسخی ندارد: https://github.com/godotengine/godot/issues/116744.
- مقایسهٔ `drivers/gles3/shaders/effects/copy.glsl` در 4.3-stable و 4.8-stable: 4.8 دو mode تازه اضافه کرده است: `mode_lens_distortion` (با `APPLY_LENS_DISTORTION` و sampler آرایه‌ای) و `mode_apply_linear_exposure_to_srgb` (با `APPLY_LINEAR_EXPOSURE_TO_SRGB`). همچنین specialization تازهٔ `CONVERT_LINEAR_TO_SRGB` و تابع `linear_to_srgb()` اضافه شده است.
- `CopyEffects` در 4.8 API تازهٔ `copy_with_lens_distortion()` و `copy_with_exposure()` دارد و `copy_to_rect()` / `copy_to_rect_3d()` اکنون پارامتر `p_linear_to_srgb` دارند. در 4.3 این modeها و پارامترها وجود ندارند.
- مسیرهای قابل‌ردیابی در 4.8: `CopyEffects` هنگام ساخت فقط نسخهٔ shader را initialize و `MODE_DEFAULT` را bind می‌کند؛ سپس `copy_to_rect` / `copy_to_rect_3d` / `copy_to_and_from_rect` / `copy_screen` / `copy_with_exposure` / تبدیل cubemap از مسیرهای رندر و TextureStorage فراخوانی می‌شوند. `rasterizer_scene_gles3.cpp` از `copy_cube_to_panorama`, `copy_screen`, `copy_with_exposure`, و کپی atlas سایه استفاده می‌کند؛ `texture_storage.cpp` در readback تکسچرها، atlasها و SDF/backbuffer از copy effects استفاده می‌کند. مسیرهای SubViewport بازی باید به این نقاط فراخوانی متصل شوند.
- نکتهٔ تشخیصی: خطای لینک به‌تنهایی نام mode/specialization را در متن لاگ فعلی نشان نمی‌دهد؛ لازم است نسخهٔ موتور درایور/renderer log را کامل روی صفحه ذخیره و نمایش دهد. هنوز علت قطعی واریانت شکست‌خورده مشخص نیست.


## Diff پروژهٔ بازی با P1 و مسیرهای واقعی copy (2026-12-26)
- `probes/p1/project.godot` یک پروژهٔ حداقلی است: فقط application/main_scene، debug file logging، display، renderer=gl_compatibility و ETC2/ASTC. صحنهٔ P1 فقط پروب خودش را اجرا می‌کند.
- `project.godot` بازی علاوه بر همان renderer/display/ETC2، یک Autoload به نام `Progress`، `quit_on_go_back=false`، emulate_touch_from_mouse، ICU text-server data، fallback_to_opengl3، MSAA 3D=1، sky reflection samples=4، specular occlusion=false، سایهٔ directional با اندازهٔ 2048 و importer defaults دارد. P1 هیچ‌یک از Environment یا scene runtime بازی را نمی‌سازد.
- `main.tscn` فقط Node3D + `scripts/main.gd` است؛ محیط در زمان اجرا ساخته می‌شود: WorldEnvironment با PanoramaSky، radiance، reflection-from-sky، ACES tonemap، adjustment و fog؛ glow خاموش است. در P2 همهٔ کلیدهای رندر بازی خاموش شدند و باز هم کرش رخ داد، پس فقط Environment/تنظیمات گرافیکی عادی توضیح کافی نیست.
- دو مسیر SubViewport به‌صورت مستقیم تأیید شدند: `scripts/minimap.gd::_make_cache` یک SubViewport شفاف و `disable_3d` می‌سازد و آن را `UPDATE_ONCE` می‌کند؛ `scripts/streamer.gd::_bake_step` یک SubViewport سه‌بعدی با دوربین orthographic، WorldEnvironment ساده و `get_texture().get_image()` دارد و سپس Image را به ImageTexture تبدیل می‌کند. این دو دقیقاً هدف P10/P11/P12 هستند.
- در Godot 4.8، `rasterizer_gles3.cpp` مسیر blit به صفحه را به `copy_with_lens_distortion` (فقط وقتی lens distortion فعال باشد)، `copy_to_rect_3d` (چند-view) یا `copy_to_rect` می‌فرستد؛ دو مورد اخیر specialization `CONVERT_LINEAR_TO_SRGB` را فقط با `linear_to_srgb=true` فعال می‌کنند. `copy_with_exposure` در `rasterizer_scene_gles3.cpp` فقط در شاخهٔ `apply_canvas_bg_exposure` انتخاب می‌شود. در پروژهٔ ما HDR 2D یا XR/lens distortion عمداً فعال نشده، پس این دو mode تازه فعلاً مظنون ضعیف‌اند.
- `rasterizer_canvas_gles3.cpp` در ممیزی مستقیم، فراخوانی مستقیم `CopyEffects` نداشت؛ مسیرهای canvas/backbuffer به عملیات TextureStorage و کپی render target وابسته‌اند. `texture_storage.cpp` در 4.8 از `copy_to_rect` برای readback بافت‌ها، atlasها و پردازش SDF/backbuffer استفاده می‌کند.
- نتیجهٔ نسخه‌ها: در 4.3 `copy_to_rect` و `copy_to_rect_3d` پارامتر color-space ندارند و lens-distortion/exposure API وجود ندارد. 4.8 علاوه بر modeهای جدید، specialization خطی→sRGB را به copy اضافه کرده است. با این حال P10–P12 باید مشخص کنند کدام مسیر واقعی بازی این کپی را فعال می‌کند؛ صرف diff شیدر برای تعیین variant شکست‌خورده کافی نیست.
- محدودیت لاگ: پیغام استاندارد Godot نام `CopyShaderGLES3` و info log درایور را می‌دهد، اما mode، bitmask specialization و defineهای تولیدشده را ثبت نمی‌کند. استخراج و نمایش کامل block خطا در برنامه اضافه شد؛ برای چاپ قطعی variant/defines نیاز به instrument کردن سورس موتور است و بدون اجازهٔ مالک انجام نمی‌شود.


## دور چهارم با گزارش کامل‌تر — 2026-12-26
- کد تشخیصی: `d12bbd7` (استخراج و ذخیرهٔ block کامل خطای درایور و پنجرهٔ اسکرولی)، `3340afc` (جدا کردن متن خلاصه از پنجرهٔ اسکرولی). هر دو CI سبز شدند: ران ۳۶۴ و ران ۳۶۵.
- ران نهایی برای تست مالک: ۳۶۵، کامیت `3340afc`، هر سه job از جمله Import، SMOKE و Export موفق. APKها: P10 ‏83,328,951 بایت؛ P11 ‏83,306,446 بایت؛ P12 ‏83,341,526 بایت. [Actions run 365](https://github.com/MohammadMahdiDev/sayeh-tehran-android/actions/runs/51982778343).
- P10 هر دو SubViewport را خاموش می‌کند (کنترل کلی)، P11 فقط کش مینی‌مپ را خاموش می‌کند، P12 فقط Bake نقشه را خاموش می‌کند. همهٔ APKها روی گوشی تست‌نشده‌اند؛ منتظر نتیجهٔ مالک هستیم.
- گزارش خطا در `user://copy_shader_report.txt` ذخیره و در ScrollContainer با فونت ۱۲ نمایش داده می‌شود. نام mode/specialization و defineها در لاگ stock موتور موجود نیست؛ برای گرفتن آن‌ها instrument کردن موتور لازم است و تا اجازهٔ مالک انجام نمی‌شود.


## تصمیم توقف مهاجرت — 2026-12-26
- مالک تأیید کرد P10، P11 و P12 هر سه در ابتدای لود روی Huawei ALI-NX1 بسته می‌شوند؛ هیچ‌کدام به منو نمی‌رسند.
- دو دور تازهٔ پروب (P6–P9 و P10–P12) علت را جدا نکردند. بنابراین طبق سقف تعیین‌شده، بررسی پروبی Godot 4.8 متوقف شد. فرضیهٔ SubViewport به‌عنوان علت اصلی تضعیف شده، اما خطای لینک `CopyShaderGLES3` همچنان ریشه‌یابی قطعی نشده است.
- پیشنهاد اجرایی: شاخهٔ `main` روی Godot 4.3 بماند و Stage H روی همان شاخه ادامه یابد. شاخهٔ `godot-4.8` برای مستندات/تحقیقات بعدی حفظ می‌شود؛ هیچ merge یا تغییر در main انجام نشده است.
- P10–P12 از نظر CI سبز بودند، اما تست گوشی ناموفق بود. این دو نتیجه مستقل‌اند.
