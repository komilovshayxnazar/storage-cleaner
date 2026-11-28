# Xotira Tozalagich (Storage Cleaner)

macOS uchun oddiy disk tozalash dasturi. Diskni skanerlab, keraksiz bo'lishi mumkin bo'lgan fayllarni topadi. O'chirish uchun fayllarni o'zingiz tanlaysiz.

## Nimalarni topadi

**Xavfsiz tozalanadi**
- Ilova keshlari (`~/Library/Caches`)
- Log fayllar (`~/Library/Logs`)
- Savat (`~/.Trash`)
- Xcode / Simulator: DerivedData, DeviceSupport, simulator keshlari
- Dasturchi keshlari: npm, pip, gradle, cargo, conda, maven va boshqalar

**Ko'rib chiqing**
- `node_modules` va Python virtual muhitlari (venv)
- O'rnatish fayllari (`.dmg`, `.pkg`, `.iso`, `.xip`)
- Downloads papkasida 90 kundan beri tegilmagan fayllar
- iPhone/iPad zaxiralari
- 500 MB dan katta fayllar

## O'chirish

- Hech narsa avtomatik o'chirilmaydi. Har safar tasdiqlash so'raladi.
- Odatda fayllar Savatga o'tkaziladi, ya'ni qaytarib olish mumkin.
- "Butunlay o'chirish" yoqilsa, fayllar to'g'ridan-to'g'ri o'chiriladi. Ularni qaytarib bo'lmaydi.

## Yig'ish

Xcode Command Line Tools kerak (`xcode-select --install`).

```bash
./build.sh
cp -R "Xotira Tozalagich.app" /Applications/
```

Savat, Documents, Desktop kabi himoyalangan papkalardagi fayllarni o'chirish uchun dasturga ruxsat bering: **System Settings → Privacy & Security → Full Disk Access**. Ruxsat bergandan keyin dasturni ⌘Q bilan yopib qayta oching.

Dastur ad-hoc imzo bilan yig'iladi. Shuning uchun har gal qayta yig'ilganda macOS uni yangi dastur deb hisoblaydi. Bunday holatda Full Disk Access ro'yxatidan eski yozuvni **−** tugmasi bilan o'chirib, dasturni qaytadan qo'shing.

Ruxsat yetmay qolgan fayllarni dastur Finder orqali Savatga o'tkazib ko'radi. Bunda macOS bir marta "Finder'ni boshqarish"ga ruxsat so'raydi.

Talab: macOS 14+.
