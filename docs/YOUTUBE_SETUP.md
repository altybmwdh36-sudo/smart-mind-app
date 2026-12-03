# تفعيل بحث YouTube في SMART MIND

## الأسرار المطلوبة في GitHub

من المستودع افتح **Settings → Secrets and variables → Actions** ثم أضف:

- `SUPABASE_ACCESS_TOKEN`: رمز وصول حساب Supabase الذي يملك مشروع SMART MIND.
- `YOUTUBE_API_KEY`: مفتاح Google Cloud بعد تفعيل YouTube Data API v3.
- `SUPABASE_ANON_KEY`: المفتاح العام (anon/publishable) لمشروع Supabase المستخدم في بناء التطبيق.

لا تضع مفتاح YouTube داخل ملفات Dart أو في المحادثات. سيُحفظ على الخادم كسر باسم `YOUTUBE_API_KEY`.

## إنشاء مفتاح YouTube

1. افتح Google Cloud Console وأنشئ مشروعاً أو اختر مشروعاً قائماً.
2. فعّل **YouTube Data API v3**.
3. أنشئ API key.
4. قيّد المفتاح ليُسمح له باستخدام YouTube Data API v3 فقط.
5. أضف المفتاح في GitHub باسم `YOUTUBE_API_KEY`.

## نشر محرك البحث

بعد إضافة الأسرار الثلاثة، افتح **Actions → Deploy SMART MIND YouTube Search → Run workflow**. سيضبط المفتاح كسر في Supabase وينشر Edge Function باسم `youtube-search`.

بعد ذلك شغّل **Build SMART MIND Android APK** لبناء التطبيق بالمفتاح العام الخاص بـ Supabase.

## حماية البحث وحدوده

- البحث يستخدم `safeSearch=strict` ويطلب الفيديوهات القابلة للتضمين فقط.
- هذا الترشيح لا يضمن أن كل نتيجة مناسبة؛ يلزم استمرار الإشراف والمراجعة داخل المنصة.
- حصة البحث الافتراضية في YouTube Data API محدودة، لذلك يستخدم الخادم تخزيناً مؤقتاً قصيراً ويجري طلباً واحداً إلى YouTube لكل عبارة بحث.
- تشغيل الفيديو يتم بواسطة مشغل YouTube الرسمي المضمّن، وليس بتنزيل ملفات الفيديو.
