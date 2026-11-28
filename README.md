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

## SSD ma'lumoti

"SSD ma'lumoti" bo'limida quyidagilar ko'rsatiladi:
- **Joy:** band va bo'sh joy, tizim o'zi bo'shata oladigan (purgeable) joy
- **Qurilma:** model, firmware, seriya raqami, ulanish turi, TRIM, FileVault
- **Sog'lig'i:** SMART holati. `smartmontools` o'rnatilgan bo'lsa, yana: qolgan resurs (%), jami yozilgan/o'qilgan hajm, ishlagan soat, harorat, xatolik bloklar
- **APFS bo'limlari:** Data, System, Preboot, VM, Recovery va har birining vazifasi
- **Swap:** RAM yetmaganda SSD'dan qancha joy olingani
- **Time Machine** lokal snapshot'lari
- **Joyni nima egallagan:** papkalar bo'yicha taqsimot

```bash
brew install smartmontools   # ixtiyoriy, yeyilish % va TBW uchun
```

## Diskka kim yozyapti

SSD'ni asosan yozish yeyadi. Bu bo'lim har 2 soniyada yangilanadi va quyidagilarni ko'rsatadi:
- Kompyuter yoqilgandan beri diskka jami qancha yozilgani, kuniga o'rtacha va hozirgi tezlik
- Yozishning qancha qismi ilovalarga, qanchasi tizimga (swap, kernel) to'g'ri kelishi
- Ilovalar ro'yxati, yordamchi jarayonlari bilan birga (masalan, Brave Helper Brave'ga qo'shiladi). Ro'yxatni jami yozilgan hajm yoki hozirgi tezlik bo'yicha saralash mumkin

## RAM va swap

RAM yetishmasa, macOS xotiradagi ma'lumotni SSD'ga chiqaradi (swap) va bu diskni yeyadi. Bu bo'lim quyidagilarni ko'rsatadi:
- Xotira bosimi (normal, yuqori yoki kritik)
- RAM taqsimoti: ilovalar, tizim, siqilgan xotira, kesh va bo'sh joy
- Swap hajmi va hozir SSD'ga qancha swap yozilayotgani
- RAM'ni eng ko'p egallagan ilovalar. Ularni shu yerning o'zidan "Yopish" tugmasi bilan yopish mumkin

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
