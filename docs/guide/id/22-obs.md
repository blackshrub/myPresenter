# Menampilkan lirik di OBS atau vMix

myPresenter mengirim layar Broadcast lewat NDI dengan latar transparan. OBS atau vMix meletakkan lirik di atas gambar kamera.

## Sebelum mulai

- Hubungkan komputer booth dan komputer OBS atau vMix ke jaringan yang sama. Satu komputer juga bisa menjalankan keduanya.
- OBS memerlukan plugin DistroAV untuk menerima NDI. vMix menerima NDI tanpa plugin.

## Mengirim layar Broadcast

1. Di **Edit**, buka **Output**.
2. Jika **Broadcast** sudah ada di daftar, pilih layar itu.
3. Jika **Broadcast** belum ada, pilih **Tambah output**.
4. Untuk output baru, ketik “Broadcast” di **Nama**.
5. Di **Tujuan**, pilih “NDI”.
6. Buka **Pengaturan lanjutan**.
7. Di **Alpha**, pilih **Straight**.
8. Pilih **Terapkan**.

Nama sumber NDI tampil di bawah **Tujuan**. myPresenter mengenali layar untuk siaran dari nama “Broadcast”.

## Menerima lirik di OBS

1. Di OBS, tambahkan “NDI Source”.
2. Pilih sumber dengan nama “Broadcast”.
3. Letakkan sumber ini di atas sumber kamera.
4. Di myPresenter, tayangkan slide lirik.
5. Periksa lirik di atas gambar kamera.

## Menerima lirik di vMix

1. Di vMix, pilih “Add Input”.
2. Buka “NDI / Desktop Capture”.
3. Pilih sumber dengan nama “Broadcast”.
4. Letakkan input ini di saluran overlay.
5. Di myPresenter, tayangkan slide lirik.
6. Periksa lirik di atas gambar kamera.

## Mengirim lirik ke switcher video lewat HDMI

Switcher seperti ATEM Mini tidak menerima NDI. Hubungkan output HDMI komputer booth ke input switcher.

1. Di **Edit**, buka **Output**.
2. Pilih **Tambah output**.
3. Di **Tujuan**, pilih monitor yang merupakan switcher.
4. Buka **Pengaturan lanjutan**.
5. Di **Untuk switcher video**, pilih **Lirik di atas hijau**.
6. Pilih **Terapkan**.
7. Di switcher, atur chroma key untuk input ini.

Jika switcher Anda hanya memiliki luma key, pilih **Lirik di atas hitam**. Latar tidak tampil di output ini.

## Mengirim lirik ke switcher video lewat SDI

Anda bisa memakai kartu SDI dari Blackmagic, misalnya DeckLink atau UltraStudio. Kartu dengan dua konektor SDI bisa mengirim key dan fill: lirik lewat satu konektor dan key-nya lewat konektor yang lain.

1. Pasang program “Desktop Video” dari Blackmagic.
2. Hubungkan kartu ke switcher.
3. Di **Edit**, buka **Output**.
4. Pilih **Tambah output**.
5. Di **Tujuan**, pilih kartu SDI.
6. Di **Untuk switcher video**, pilih **Key dan fill**.
7. Pilih **Terapkan**.
8. Di switcher, pilih kedua input sebagai fill dan key.
9. Di ATEM, nyalakan “Pre Multiplied Key”.

Sinyal kartu tampil di bawah **Tujuan**. Frame rate harus sama dengan switcher. Untuk mengubahnya, pakai **Frame rate semua output**.

Jika kartu hanya punya satu konektor, pilih **Lirik di atas hijau** atau **Lirik di atas hitam**. Output SDI tidak mengirim suara.

## Jika gambar belum benar

- Jika sumber tidak ada di daftar, periksa [status penerima](14-previews.md) dan jaringan.
- Jika tepi huruf gelap, ubah **Alpha** ke **Premultiplied**.
- Jika suara terdengar dua kali, matikan **Kirim audio melalui NDI** di **Pengaturan**.
- Untuk memindahkan lirik ke bagian bawah gambar, ubah tata letak Broadcast di [preset tampilan](04-looks-and-stage.md).
