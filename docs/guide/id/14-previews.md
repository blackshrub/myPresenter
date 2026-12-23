# Layar di panel Tayang

Di **Live**, panel **Tayang** menunjukkan **Layar jemaat**, **Broadcast**, dan **Stage**. Nama yang Anda ketik sendiri di pengaturan output tetap dipakai.

- Untuk memeriksa penerima NDI, pilih gambar layar yang menunjukkan status penerima.
- Untuk [menyembunyikan tayangan di satu layar](04-looks-and-stage.md), pilih ikon mata di samping namanya.
- Untuk kembali dari **Kesiapan**, tekan Esc.

## Memantau Broadcast sambil mengedit

1. Di **Live**, klik kanan gambar Broadcast.
2. Pilih “Buka Broadcast di jendela”.
3. Beralih ke **Edit**.

Pilihan yang sama tersedia di hasil pencarian Broadcast (Ctrl+K).

Untuk memperbesar gambar, pilih **Layar penuh**. Di Windows, **Selalu di depan** menjaga gambar tetap terlihat di atas jendela lain.

Jika sambungan putus, periksa waktu gambar terakhir. Menutup jendela tidak mematikan tayangan.

## Status penerima NDI

Arahkan penunjuk ke gambar layar untuk membaca keterangan status. Jika audio sempat terputus, keterangan ini juga menunjukkan lamanya gangguan.

- **vMix PGM** berarti penerima menayangkan output ini.
- **vMix PVW** berarti penerima menampilkan output ini di pratinjau.
- “1 penerima” berarti satu aplikasi membaca output tanpa melaporkan status tayang atau pratinjau.
- **Belum tersambung ke layar** berarti tidak ada aplikasi atau TV yang membaca output ini. Periksa vMix atau TV yang memakai output ini. Layar cadangan boleh dibiarkan.

PGM dan PVW adalah istilah pada mixer. NDI melaporkan status dari penerima. Nama aplikasi penerima tidak diketahui dari status ini.

## Jika gambar tersendat

myPresenter memeriksa setiap layar dengan penerima aktif. **Kesiapan** memberi peringatan jika myPresenter melewatkan lebih dari 1% frame dalam 20 detik. Angka ini mencakup frame yang terlewat saat myPresenter menyiapkan atau mengirim gambar.

1. Pilih gambar layar di **Tayang**.
2. Periksa nama layar dan persentasenya di **Kesiapan**.
3. Periksa gambar di layar tujuan.
4. Tutup aplikasi yang tidak Anda perlukan untuk ibadah.
5. Periksa kembali setelah 20 detik.

## Contoh di gereja

- **Layar jemaat** mengirim tayangan jemaat ke vMix untuk dinding LED.
- **Broadcast** mengirim teks di bagian bawah gambar untuk siaran YouTube.
- **Stage** menampilkan materi bagi petugas di panggung.
