روی مخزن MohammadMahdiDev/sayeh-tehran-android (بازی «سایه»، Godot 4.3، اندروید) کار می‌کنی. اول docs/HANDOFF_FA.md (آخرین بندهای 10cj) و همین فایل را بخوان.

وضعیت (۵ دی ۱۴۰۵)
• main آخرین کامیت کد: fb8c099 (مرحلهٔ ۳، CI 296 سبز، APK حدود 139,881,129 بایت). فقط حدود ۱۰ مگابایت تا سقف ۱۵۰ مگ جا هست.
• انجام شد:
  1. ادغام wip در main: 954f907 (CI 293).
  2. ماشین‌ها: d5dc18f (CI 294). CarModels.EXTRA (۱۶ مدل models_sk و models_muse با dir، yaw، no_wheels، no_doors، opaque، work/heavy)، HANDLING هر مدل، TRAFFIC_RULES و traffic_chance، در main.gd: special_cars، _main_astar (جاده‌های اصلی از lanes.json)، _give_main_route، _update_special_traffic؛ smoke: SMOKE EXTRACAR و SMOKE TRAFFICRULES.
     بعدش a8d76b7 (CI 295): پراید ۱۵۰ km/h، Car.PULL از ۳٫۳ به ۳٫۶ (شتاب همه کمی بیشتر)، پیکان ۱۲۰ حالا کندتر از پراید است (عمداً، خواست صاحب پروژه).
  3. موتور جاوا و کلاه: fb8c099 (CI 296). BIKES.bike_jawa با _build_sk_bike (ادغام مش، جلو −X در فایل)، پارک کنار ۱۲۵؛ Person.set_helmet روی استخوان Head فقط وقت سواری موتور؛ smoke: SMOKE JAWA.
• جهت جلوی مدل‌ها با نمای کناری تعیین شد؛ yaw مدل‌های اریب پک civil در EXTRA ثبت است.

کارهای مانده (به ترتیب، هر مرحله یک کامیت، بعد از هر مرحله منتظر تأیید من بمان)
4. درخت‌ها (assets/models_sk/tree_park_1/2.glb) در پارک‌ها و بعضی بلوارها با جای‌گذاری آفلاین مثل tools/park_models_place.py (از street_kit_place.py برای آسفالت و ساختمان استفاده کن: ۰٫۵ متر از آسفالت، ۰٫۳ متر از ساختمان)، مقیاس تصادفی ۰٫۷ تا ۱٫۳، چند ده تا. MultiMesh یا ادغام تا draw call زیاد نشود. یک خط اسموک.
5. قطار (train_tangara، ≈۵۴ متر) روی ویادوکت مترو (scripts/metro_viaduct.gd، الان گرهٔ Train دارد) رفت‌وبرگشت حدود ۶۰ km/h، فقط نزدیک بازیکن رندر شود.
6. پیکان سواری و وانت و اتوبوس Muse (EXTRA: paykan، paykan_pickup، citybus_muse) در ترافیک و پارک‌شده؛ باکس پیک (assets/models_muse/delivery_box.glb) پشت موتور ۱۲۵ آرش. اتوبوس Muse هم فقط جادهٔ اصلی (TRAFFIC_RULES با main_only).
7. مدل‌هایی که صاحب پروژه فرستاده ولی هنوز در مخزن نیستند (zip را دوباره از او بخواه):
   • پژو پارس «Pars free» (CC-BY-4.0، mahdi0098.2o2، حدود ۲۰ مگ با بافت PNG و داخل کابین): سبک کن، جای مدل قرضی ورودی "pars" (الان فایل p405) بنشیند. ورودی "405" دست نخورد.
   • نردهٔ وسط خیابان «Urban Road Center Barrier» (Sketchfab Standard، Graphend، خیلی سبک).
   • میدان آزادی با چمن و حوض «Azadi Tower, Tehran: exterior and square» (Sketchfab Standard، Alborz Darian، حدود ۲۵۱ هزار مثلث و ۲۱ مگ، حدود ۷۶۰ متر): باید خیلی سبک شود تا APK زیر ۱۵۰ مگ بماند.
   سبک‌سازی: assets/models_sk/optimize.py با Blender (blender -b -P optimize.py -- "<پوشه>:<نام>:<سقف مثلث>"، بافت ۵۱۲). به CREDITS.md و جدول README اضافه کن.
8. هنوز از صاحب پروژه بخواه (Sketchfab، Downloadable، ترجیحاً CC-BY، زیر ۱۰۰ هزار وجه، بدون پلیس و نظامی): دنا، هوندا CG125، قطار مترو ساده شبیه تهران، زن عابر با روسری و مانتوی تا زانو، گاری دستفروش، کامیونت، تیبا/ساینا/کوئیک/شاهین/رانا/ری‌را.

قوانین (همه لازم)
• پاسخ فارسی، پیام کامیت انگلیسی. هرگز force-push نکن، فایل یا شاخه پاک نکن. فقط فایل‌های لازم را اضافه کن (نه .import، .uid، __pycache__، assets/cars).
• هر کامیت: CI سبز، APK زیر ۱۵۰ مگابایت، کاملاً آفلاین، آرتیفکت sayeh-debug-apk. دو بار شکست روی یک تغییر = توقف و گزارش.
• اسموک قبل از کامیت: godot --headless --path . --import و بعد godot --headless --path . -- --smoke باید SMOKE OK بدهد (Parameter "m" is null عادی است).
• HUD زیر ۲۰ draw call (الان ۲۱ تا ۲۲، باگ باز). روی گوشی DirAccess روی res:// ممنوع؛ وضعیت سراسری در autoload.
• بدون کپی مستقیم GTA؛ بدون پلیس، امنیتی، سیاسی، مذهبی، گنگ. آرش پیک است. زنان عابر با روسری و مانتوی تا زانو.
• میدان آزادی یک‌طرفه پادساعتگرد. بدون اجازه: تغییر خطوط کمربندی، سایه بیشتر از ۱۲۰ متر، تراکم بر اساس نوع جاده، BRT.
• گزارش هر مرحله: کار انجام‌شده، کامیت، شماره و وضعیت CI، حجم APK، مشکلات باز، سؤال‌ها، جملهٔ «روی گوشی تست نشده»، لینک Actions. یادداشت فاز در docs/HANDOFF_FA.md، تست گوشی در docs/PHONE_TESTS.md.
• مصرف روزانه را بپا؛ نزدیک ۸۰ تا ۸۵ درصد کار را روی شاخهٔ wip ذخیره کن و پرامپت ادامه بده.

مشکلات و سؤال‌های باز
• چرخ‌های models_sk و جاوا نمی‌چرخند (جزو بدنه‌اند). مدل‌های Muse رنگ رأسی ثابت دارند.
• جهت لبهٔ کلاه و جای زین جاوا روی صفحه دیده نشده؛ اگر برعکس بود Person.set_helmet (Basis چرخش PI) را عوض کن.
• از 10ch: واژگونی روی گوشی زود است یا دیر؟ لنگر بدنه کافی است؟ عددهای FPS بیلد ۲۸۳ در ارم و اکباتان.
