# Menampilkan lirik di OBS atau vMix

myPresenter mengirim layar Broadcast lewat NDI dengan latar transparan. OBS atau vMix meletakkan lirik di atas gambar kamera.

## Sebelum mulai

- Hubungkan komputer booth dan komputer OBS atau vMix ke jaringan yang sama. Satu komputer juga bisa menjalankan keduanya.
- OBS memerlukan plugin DistroAV untuk menerima NDI. vMix menerima NDI tanpa plugin.

## Mengirim layar Broadcast

1. Di **Edit**, buka **Output**.
2. Pilih **Tambah output NDI**.
3. Di **Nama**, ketik “Broadcast”.
4. Buka **Pengaturan lanjutan**.
5. Di **Alpha**, pilih **Straight**.
6. Pilih **Terapkan**.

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

## Jika gambar belum benar

- Jika sumber tidak ada di daftar, periksa [status penerima](14-previews.md) dan jaringan.
- Jika tepi huruf gelap, ubah **Alpha** ke **Premultiplied**.
- Jika suara terdengar dua kali, matikan **Kirim audio melalui NDI** di **Pengaturan**.
- Untuk memindahkan lirik ke bagian bawah gambar, ubah tata letak Broadcast di [preset tampilan](04-looks-and-stage.md).
