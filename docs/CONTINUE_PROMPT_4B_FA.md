روی مخزن MohammadMahdiDev/sayeh-tehran-android (بازی «سایه»، Godot 4.3، اندروید) کار می‌کنی. اول docs/HANDOFF_FA.md (بندهای 10cj) و docs/CONTINUE_PROMPT_10CJ_FA.md و همین فایل را روی شاخهٔ wip بخوان. همهٔ قوانین CONTINUE_PROMPT_10CJ_FA.md پابرجاست.

وضعیت (۵ دی ۱۴۰۵، صبح)
• main بدون تغییر: 1898496 (CI 297 سبز). مرحلهٔ 4b نیمه‌کاره فقط روی شاخهٔ wip ذخیره شده (کامیت «WIP 4b»)، هنوز به main نرفته و اسموک کامل رویش اجرا نشده.

مرحلهٔ 4b، کار انجام‌شده روی wip (فایل‌ها: scripts/car.gd، scripts/main.gd، scripts/player.gd)
۱. چپ‌کردن: علت پیدا شد. در Car.drive، _tip_check با نیروی جانبیِ «درخواستی» صدا زده می‌شد و در HANDLING آستانهٔ flip از grip کمتر است (مثلاً پراید grip 8.2، flip 7.0)، پس هر پیچ تند در حد چسبندگی بعد از ۰٫۳ ثانیه ماشین را چپ می‌کرد. حالا بار بدنه = نیروی جانبیِ واقعیِ لاستیک (min(want, lat_cap)) + ۰٫۱۵ از اضافهٔ درخواست (TIP_OVER)، آستانه = flip × TIP_MARGIN (۱٫۵۵، یعنی مرکز جرم پایین‌تر)، نگه‌داشتن TIP_HOLD = ۰٫۶ ثانیه. عددهای HANDLING دست نخوردند.
   اندازه‌گیری (۹ مدل ایرانی: pride، paykan، paykan_pickup، tondar، 206، 405، pars، samand، taxi_sk؛ سرعت ۶۰ تا ۱۴۰ km/h، فرمان ۰٫۳ تا ۱٫۰، ۱٫۵ ثانیه): قبل ۵۲۶ از ۶۴۸ (۰٫۸۱۲)، بعد ۹۹ از ۶۴۸ (۰٫۱۵۳)، یعنی نسبت ۰٫۱۹. هنوز پراید و پیکان بیشتر از بقیه چپ می‌کنند.
   چپ‌کردن در تصادف: تابع جدید Car._crash_tip؛ ضربهٔ پهلو (|basis.x·n| ≥ ۰٫۶) با سرعت بستن ≥ CRASH_TIP=16 m/s از چیزی هم‌وزن یا سنگین‌تر، فقط ماشین بازیکن با flip_kmh > 0.
۲. لگ تصادف: علت اصلی hit-stop فاز 9f در player.gd بود (Engine.time_scale = 0.05 به مدت ۶۰ میلی‌ثانیه در هر ضربهٔ ≥ ۸)؛ حذف شد، لرزش دوربین ماند. احتمال دوم: کامپایل شیدر رنگ آسیب (car_paint.gdshader) روی اولین ضربهٔ هر مدل؛ در main._warm_up حالا روی بدنهٔ هر ماشین warm-up متریال Car._paint_mat_for (حالا static) گذاشته می‌شود. dent و صدا قبلاً پیش‌بارگذاری بودند.
۳. پرتاب ماشین روبه‌رو: در Car.shove سرعت ضربه با KNOCK_MAX=9 m/s سقف دارد، چرخش ۰٫۳۵→۰٫۱۲ و سقف SPIN_MAX=1.8 rad/s (قبلاً ۴)؛ KNOCK_FRICTION ۷→۸، SPIN_FRICTION ۳→۳٫۵؛ در _handle_hits ضربه = closing × share × 1.15 (بازگشت ۰٫۱۵)، هل کناری ۰٫۱→۰٫۰۵. حرکت عمودی از قبل صفر است (پرتاب به هوا نداریم).
۴. اسموک: در _rollover_test حلقهٔ sweep با خط «SMOKE ROLLOVER sweep … ratio=» (اگر ratio > 0.3 یا صفر چپ‌شدن ← شکست؛ ROLL_RATE_OLD=0.812). در _crash_test خط «SMOKE CRASH hit_frame_ms=… other_v=… max=… time_scale=…» (شکست اگر other_v > KNOCK_MAX یا time_scale ≠ 1 یا فریم برخورد > ۶۰ ms).

کار بعدی تو (به ترتیب)
۱. git fetch؛ شاخهٔ wip را بگیر، سه فایل بالا را روی main بیاور (فقط همین سه فایل؛ wip را merge نکن).
۲. godot --headless --path . --import و بعد godot --headless --path . -- --smoke؛ باید SMOKE OK بدهد. این‌ها را چک کن: تست قدیمی «pride در ۱۰۰ km/h با فرمان کامل چپ می‌کند» هنوز true باشد (اگر نشد، فقط TIP_MARGIN را کمی پایین بیاور یا تست را با فرمان ۱٫۰ و ۱۲۰ km/h کن)، خط CRASH قدیمی (پارک‌شده بیشتر از ۱ متر جابه‌جا شود)، و ratio حدود ۰٫۲.
۳. خطای «PEDESTRIAN pass 1 … phase FAILED» در لاگ از قبل هم بود (اسموک باز OK می‌دهد)؛ بررسی‌اش اختیاری است.
۴. یک کامیت «Phase 10cj step 4b: cars roll over a fifth as often, no hit-stop lag, believable crash shove» روی main، CI سبز، APK زیر ۱۵۰ مگ. یادداشت در docs/HANDOFF_FA.md. گزارش کامل طبق قانون (با «روی گوشی تست نشده» و لینک Actions) و منتظر تأیید صاحب پروژه بمان.
۵. بعد از تأیید: مرحله‌های ۵ تا ۸ از docs/CONTINUE_PROMPT_10CJ_FA.md (قطار، پیکان/وانت/اتوبوس Muse و باکس پیک، مدل‌های incoming، درخواست مدل‌ها).

سؤال برای صاحب پروژه بعد از تست گوشی: چپ‌کردن الان کافی کم شده؟ لگ لحظهٔ تصادف رفت؟ پرت‌شدن ماشین روبه‌رو طبیعی است؟
