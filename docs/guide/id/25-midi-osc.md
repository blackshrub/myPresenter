# Mengganti slide dengan MIDI atau OSC

Pedal, pad, atau keyboard MIDI bisa mengganti slide. Program lain dan tablet bisa melakukannya dengan pesan OSC.

## Menyambungkan alat MIDI

1. Sambungkan alat ke komputer booth.
2. Buka **Pengaturan**.
3. Pilih **MIDI dan OSC**.
4. Pilih alat Anda di **Alat MIDI**.
5. Tekan satu tombol di alat itu.
6. Pilih fungsi tombolnya.
7. Ulangi langkah 5 dan 6 untuk tombol lainnya.
8. Tutup **Pengaturan**.

Selama halaman **MIDI dan OSC** terbuka, tombolnya tidak mengubah layar.

Jika sambungan alat terputus, tombolnya bekerja lagi setelah alat disambungkan.

## Fungsi yang bisa dipilih

- **Slide berikutnya** dan **Slide sebelumnya** mengikuti rundown.
- **Kartu berikutnya** dan **Kartu sebelumnya** pindah ke kartu lain di rundown.
- “Verse berikutnya”, “Chorus berikutnya”, dan bagian lain pindah ke bagian itu di lagu yang sedang tampil.
- **Slide 1, lalu slide 2, 3, 4 di tombol berikutnya** memberi setiap slide satu tombol. Misalnya, jika Anda memilihnya untuk nada 36, nada 38 menampilkan slide 3.
- **Kosongkan slide** dan **Kosongkan semua** mengosongkan layar.

Slide yang Anda siapkan dengan klik kanan hanya berlaku untuk tombol **Lanjut**. Tombol MIDI dan pesan OSC tidak memakainya.

## Menerima pesan OSC

1. Buka **Pengaturan**.
2. Pilih **MIDI dan OSC**.
3. Aktifkan **Terima pesan OSC**.
4. Di program lain itu, ketik alamat jaringan komputer booth.
5. Di program lain itu, ketik angka dari **Port UDP**.

Semua perangkat di jaringan ini lalu bisa mengganti slide. OSC hanya untuk jaringan yang Anda percaya.

Windows bisa bertanya satu kali apakah myPresenter boleh memakai jaringan. Pilih “Izinkan”.

## Pesan OSC

- `/mypresenter/next` menampilkan slide berikutnya.
- `/mypresenter/previous` menampilkan slide sebelumnya.
- `/mypresenter/next-card` pindah ke kartu berikutnya.
- `/mypresenter/previous-card` pindah ke kartu sebelumnya.
- `/mypresenter/slide/3` menampilkan slide 3 dari lagu yang sedang tampil.
- `/mypresenter/section/Chorus` pindah ke chorus berikutnya di lagu itu.
- `/mypresenter/clear-text` mengosongkan slide.
- `/mypresenter/clear-all` mengosongkan semua.

Tombol yang mengirim 1 saat ditekan dan 0 saat dilepas mengganti slide satu kali.
