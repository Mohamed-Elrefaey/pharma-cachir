# بناء مثبّت Pharma Cachir

مثبّت Windows واحد (EXE) يتضمّن التطبيق ومتطلبات MSVC، ويمنع التثبيت أثناء تشغيل البرنامج.

## المتطلبات
- [Inno Setup 6](https://jrsoftware.org/isdl.php) (المُصرِّف `ISCC.exe`).
- ملف `vc_redist.x64.exe` من Microsoft ([التنزيل](https://aka.ms/vs/17/release/vc_redist.x64.exe)).

## خطوات البناء

```powershell
# 1) بناء نسخة الإصدار
flutter build windows --release

# 2) ضع متطلبات MSVC في مجلد redist
New-Item -ItemType Directory -Force installer\redist
# انسخ vc_redist.x64.exe إلى installer\redist\

# 3) صرّف المثبّت
& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" installer\pharma_cachir.iss
```

الناتج: `installer\output\PharmaCachirSetup.exe`

## ملاحظات
- **Mutex**: يُنشئ التطبيق ميوتكس `PharmaCachirMutex` عند التشغيل (في `windows/runner/main.cpp`).
  يستخدمه المثبّت (`AppMutex`) لمنع التثبيت أثناء التشغيل، ويمنع أيضًا فتح أكثر من نسخة.
- **MSVC**: يُتخطّى تثبيت الـ redistributable إذا كان مثبّتًا مسبقًا (فحص السجل).
- قاعدة البيانات والنُسخ الاحتياطية تُحفظ في مجلد بيانات المستخدم، لا في مجلد التثبيت،
  فلا تتأثر عند إلغاء التثبيت أو الترقية.
