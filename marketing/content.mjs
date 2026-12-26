import { guideHome, remoteLinks } from './features-page.mjs'
// One source for the links under the stage and the matching import instructions.
export function formats(t) {
  return [
    ['canva', 'Canva', t('Tautan tampilan publik', 'Public view links'),
      t('Di Canva, pilih Bagikan → Tautan tampilan publik. Tempel tautan di myPlan atau myPresenter. Periksa setiap halaman, animasi, dan suara sebelum ibadah. Jika Canva meminta login, minta file PDF atau MP4 dari pembicara.',
        'In Canva, select Share → Public view link. Paste the link into myPlan or myPresenter. Check the slides, motion and sound before the service. If Canva asks you to sign in, request a PDF or MP4 from the speaker.')],
    ['drive', 'Google Drive', 'PDF · PPTX · Google Slides',
      t('Di myPlan, buka Berkas → Drive atau Canva. Tempel tautan ke satu file yang bisa dilihat dan diunduh oleh siapa saja yang memiliki tautan. Google Slides diimpor sebagai PDF statis. Untuk materi privat, unggah file langsung ke kartu.',
        'In myPlan, open Files → Drive or Canva. Paste a link to a single file that anyone with the link can view and download. Google Slides imports as a static PDF. For private material, upload the file directly to the card.')],
    ['pptx', 'PowerPoint', t('Teks, font, dan animasi', 'Text, fonts and builds'),
      t('Impor file .pptx dan tinjau animasi per klik. Sesuaikan teks, font, dan transisi yang didukung di myPresenter. Aplikasi dapat mengunduh font yang tersedia di katalognya. Bandingkan dengan sumber asli karena efek kompleks bisa berubah.',
        'Import a .pptx file and step through the builds. Edit supported text, fonts and transitions in myPresenter. The app can download missing fonts from its catalogue. Check complex effects against the original presentation.')],
    ['pdf', 'PDF', t('Pilihan dan urutan halaman', 'Select and order pages'),
      t('Pilih halaman yang akan ditayangkan, atur urutannya, lalu sisipkan video di antara slide. Nomor halaman asli membantu operator mengikuti catatan pembicara.',
        'Choose the pages to present, arrange them and insert a video between slides. Original page numbers help the operator follow the speaker’s notes.')]
  ]
}

export function boothViews(t) {
  return [
    ['live', 'Live & Edit', t('Siapkan bagian berikutnya', 'Prepare the next cue'),
      t('Buka Edit untuk menyiapkan lagu berikutnya. Tayangan yang sedang berjalan tetap terlihat. Kembali ke Live dengan Ctrl+Tab. Saat khotbah, sisipkan ayat lalu kembali ke slide dan langkah semula.',
        'Open Edit to prepare the next song while the current slide stays on screen. Use Ctrl+Tab to return to Live. During a sermon, show a Bible passage and return to the same slide and build.')],
    ['access', t('Akses booth', 'Booth access'), t('Pilih siapa yang terhubung', 'Manage connected devices'),
      t('Bagikan ID enam karakter dan kode tetap empat digit kepada tim. Perangkat myPlan tetap terdaftar sampai aksesnya dicabut. Putuskan satu perangkat tanpa mengganggu perangkat lain atau tayangan.',
        'Share the six-character ID and fixed four-digit passcode with your team. Paired myPlan devices stay registered until you revoke access. Disconnect one device without interrupting the others or the show.')],
    ['backup', t('Cadangan', 'Backups'), t('Lanjutkan di komputer lain', 'Move to another computer'),
      t('myPresenter Sync dapat mencadangkan lirik, rundown, pengaturan, dan media ibadah yang dipilih meski aplikasi ditutup. Saat Live, unggahan media dijeda. Pulihkan cadangan di Windows atau Mac dan periksa kembali layar serta audio.',
        'myPresenter Sync can back up lyrics, rundowns, settings and media for the selected service after you close the app. Media uploads pause during Live. Restore on Windows or Mac and check the displays and audio.')]
  ]
}

export function demos(t) {
  return [
    {
      id: 'pengumuman-live', time: '0:22', icon: 'broadcast',
      title: t('Ulangi pengumuman', 'Loop announcements'),
      text: t('Beri waktu berbeda untuk setiap gambar. Musik berhenti sejenak saat video bersuara diputar, lalu berlanjut. Hitung mundur tetap terlihat.',
        'Set a duration for each image. The music pauses for a video with sound, then resumes where it left off. The countdown stays on screen.'),
      description: t('Operator memulai segmen. Gambar berganti ke video, lalu kembali ke gambar. Perhatikan status musik di atas dan hitung mundur di layar Audience.',
        'The operator starts a segment. A video plays between two stills. Watch the music status at the top and the countdown on the Audience screen.')
    },
    {
      id: 'kontras-ayat', time: '0:26', icon: 'type',
      title: t('Atur tampilan ayat', 'Format Scripture'),
      text: t('Bagi ayat panjang menjadi beberapa slide. Atur lebar teks, huruf, dan kontras pada pratinjau tiap layar. Simpan khusus untuk kartu itu.',
        'Split a long verse across slides. Adjust text width, type and contrast on each display preview. Save the changes for one card.'),
      description: t('Operator membuka slide kedua Yohanes 3:16, memilih teks di layar Audience, mengatur tampilannya, lalu memeriksa keterbacaan slide.',
        'The operator opens the second slide of John 3:16, selects the text on the Audience screen, adjusts the layout and checks readability.')
    },
    {
      id: 'atur-pemutaran', time: '0:31', icon: 'cut',
      title: t('Potong video', 'Trim video'),
      text: t('Tonton video sambil memilih titik awal dan akhir. Putar bagian pilihan sebelum menyimpannya ke kartu. File asli tetap utuh.',
        'Watch the clip as you set the start and end points. Play the selection before you save it to the card. The source file stays intact.'),
      description: t('Operator memilih kartu video, menggeser batas waktu, memutar bagian yang dipilih, lalu menerapkan potongan itu ke kartu.',
        'The operator opens a video card, moves the trim handles, plays the selection and applies it to the card.')
    },
    {
      id: 'pustaka-presentasi', time: '0:28', icon: 'slides',
      title: t('Pustaka presentasi', 'Presentation library'),
      text: t('Temukan materi khotbah dari gambar sampulnya. Periksa urutan slide PDF atau PowerPoint dan tambahkan ke segmen yang dituju.',
        'Find a sermon presentation by its cover. Check the PDF or PowerPoint slides and add the presentation to the right segment.'),
      description: t('Operator membuka Pustaka, melihat isi presentasi dari sampul, memilih materi, lalu menambahkannya ke rundown.',
        'The operator browses covers in the library, previews slides and adds a presentation to the rundown.')
    }
  ]
}

// Sources in docs/perf: media-followup (Space), gpu-contention (run 4),
// media-paths (Hap5, images and idle video). Keep the scope beside each result.
export function benchmarks(t) {
  return [
    [t('37,8','37.8'), 'ms', t('Respons tiga layar', 'Three-display response'),
      t('Median dari tombol Spasi di Web sampai ketiga pratinjau lokal berubah.',
        'Median from Space in the browser to all three local previews changing.')],
    [t('2,0','2.0'), 'ms', t('Kerja per frame', 'Frame processing'),
      t('Median waktu kerja engine untuk lirik statis dengan NDI aktif.',
        'Median engine work per frame for static lyrics with NDI active.')],
    [t('0,8','0.8'), '%', t('Beban GPU', 'GPU activity'),
      t('Aktivitas unit komputasi GPU untuk lirik statis, turun dari 9,3%.',
        'GPU compute activity for static lyrics, down from 9.3%.')],
    ['0', t('frame', 'frames'), t('Terlewat saat ganti slide', 'Skipped on slide changes'),
      t('Dalam 1.551 pergantian slide pada 60 fps, tidak ada frame yang terlewat.',
        'In 1,551 slide changes at 60 fps, the engine skipped no frame.')]
  ]
}

export function methods(t) {
  return [
    [t('Video 1080p60 di Mac dan Windows', '1080p60 on Mac and Windows'),
      t('Dalam uji 72 detik, MacBook Pro M4 Pro menyelesaikan 4.320 dari 4.320 frame dengan Metal dan VideoToolbox. PC Windows dengan RTX 3080 Ti menyelesaikan 4.319 dari 4.320 frame dengan DirectX 12 dan dekode perangkat lunak.',
        'In a 72-second test, an M4 Pro Mac completed 4,320 of 4,320 frames with Metal and VideoToolbox. A Windows PC with an RTX 3080 Ti completed 4,319 of 4,320 frames with DirectX 12 and software decoding.'),
      t('Uji internal memakai kandidat 0.4.0, video H.264 yang sama, tiga tujuan internal dan audio virtual. Hasil ini tidak mengukur latensi proyektor, jaringan, atau speaker.',
        'This internal test used a 0.4.0 release candidate, the same H.264 clip, three internal outputs and virtual audio. It did not measure projector, network or speaker latency.')],
    [t('Respons tombol Spasi','Space key response'),
      t('24 kali perpindahan di Chromium melalui gateway publik. Browser dan core Linux 1.30 berada di mesin yang sama. Pada 60 Hz dengan dua output 1280 × 720 dan satu 1024 × 768, median perubahan terakhir dari tiga pratinjau lokal adalah 37,8 ms dan persentil ke-95 adalah 67,6 ms.',
        '24 slide changes in Chromium through the public gateway. The browser and Linux core 1.30 ran on the same machine at 60 Hz with two 1280 × 720 outputs and one 1024 × 768 output. The last of the three local previews changed in 37.8 ms at the median and 67.6 ms at the 95th percentile.'),
      t('Pratinjau lokal diukur dari piksel dalam memori bersama, hingga 416 × 256. Pratinjau Audience yang kembali ke browser memerlukan median 117,9 ms. Waktu hingga piksel menyala pada panel fisik belum diukur.',
        'The test read preview pixels up to 416 × 256 from shared memory. The Audience preview took a median of 117.9 ms to return to the browser. The test did not measure the physical display.')],
    [t('Render dan NDI','Rendering and NDI'),
      t('Dua putaran masing-masing 75 detik per skenario di Linux dengan Tesla T4, tiga sumber NDI 6, dan pratinjau aplikasi aktif. Pengujian berlangsung di jaringan loopback terisolasi. Nilai p99 adalah batas waktu yang mencakup 99% frame dalam sampel.',
        'Two 75-second runs per scene on Linux with a Tesla T4, three NDI 6 sources and app previews enabled. The test ran on an isolated loopback network. The p99 value is the time within which 99% of the sampled frames completed.'),
      t('Persentase GPU menunjukkan aktivitas unit komputasi (SM). Waktu kerja per frame mengukur engine sampai frame diserahkan untuk dikirim. Kompresi, perjalanan di jaringan, dan tampilan di penerima membutuhkan waktu tambahan.',
        'GPU percentages show streaming multiprocessor (SM) activity. Frame time measures the work the engine does before it hands off each frame. Compression, network transit and receiver display take additional time.')],
    ['Hap Alpha',
      t('Untuk satu frame 1920 × 1080, tekstur BC3 memerlukan 2.073.600 byte dibanding 8.294.400 byte untuk RGBA8. Selisih 75% berlaku untuk data tekstur yang dikirim ke GPU. Ukuran file dan bandwidth NDI dihitung terpisah.',
        'For one 1920 × 1080 frame, the BC3 texture uses 2,073,600 bytes compared with 8,294,400 bytes for RGBA8. The 75% reduction applies to texture uploads. File size and NDI bandwidth are separate measures.'),
      t('Pada enam frame uji, termasuk sesudah pengulangan, nilai alpha sama dengan hasil FFmpeg. Selisih terbesar pada kanal warna adalah 7 dari 255 tingkat.',
        'Across six test frames, including one after a loop, alpha matched the FFmpeg output. The largest colour channel difference was 7 levels out of 255.')],
    [t('Gambar dan memori', 'Images and memory'),
      t('Pada Xeon Gold 6138 dengan AVX2, waktu median untuk membaca, mengoreksi orientasi, memperkecil, dan mengubah satu JPEG 3840 × 2160 ke RGBA 2048 × 1152 turun dari 552,21 ke 56,47 ms. Sampel PNG transparan turun dari 495,59 ke 91,87 ms. Tiap sampel diuji 11 kali setelah tiga putaran pemanasan.',
        'On a Xeon Gold 6138 with AVX2, median time to read, orient, resize and convert a 3840 × 2160 JPEG to 2048 × 1152 RGBA fell from 552.21 to 56.47 ms. The transparent PNG sample fell from 495.59 to 91.87 ms. Each sample ran 11 times after three warmups.'),
      t('Dalam uji renderer terpisah, empat video 1080p pernah tampil dan satu tetap terlihat. Setelah tiga decoder dilepas, memori GPU rata-rata turun dari 521 ke 344 MiB. Hasil bergantung pada video yang masih diperlukan oleh layar dan audio.',
        'In a separate renderer test, one of four previously shown 1080p videos remained visible. Releasing the other three decoders reduced average GPU memory from 521 to 344 MiB. Savings depend on which videos the outputs and audio still need.')]
  ]
}

export function specs(t) {
  return [
    ['materi', 'library', t('Lirik, Alkitab, dan presentasi', 'Lyrics, Scripture and slides'), [
      [t('Lagu dan medley', 'Songs and medleys'),
        t('Tempel lirik, periksa pembagian bait dan refrein, lalu susun urutan untuk ibadah ini. Tampilkan terjemahan di bawah lirik dan atur gaya tiap bahasa per layar.',
          'Paste lyrics, review verses and choruses, then set the order for this service. Add a translation under the lyrics and style each language per display.')],
      [t('Lagu dalam 37 bahasa', 'Songs in 37 languages'),
        t('Pilih bahasa lagu, dari Afrikaans sampai Zulu, termasuk Mandarin, Jepang, Korea, Thai, Hindi, dan Tamil. Aplikasi menebak bahasanya saat lirik ditempel dan mengenali judul bagian seperti Coro, Strophe, 副歌, dan 후렴.',
          'Choose the language of a song, from Afrikaans to Zulu, with Chinese, Japanese, Korean, Thai, Hindi and Tamil among them. The app suggests it when you paste the lyrics, and knows section names such as Coro, Strophe, 副歌 and 후렴.')],
      [t('Ayat Alkitab', 'Scripture'),
        t('Cari dengan referensi atau kata kunci, pilih terjemahan yang tersedia, dan pisahkan ayat panjang. Sisipkan bacaan saat khotbah lalu kembali ke slide sebelumnya.',
          'Search by reference or keyword, choose an available translation and split long verses. Bring up a passage during a sermon, then return to the previous slide.')],
      [t('Alkitab Mandarin', 'Chinese Bible'),
        t('Union Version 1919 (和合本) sudah ada di aplikasi, dalam aksara tradisional dan sederhana. Pencarian mengenali nama kitab dalam 15 bahasa, jadi Anda bisa mengetik 約翰福音 3:16 atau Juan 3:16.',
          'The Union Version of 1919 (和合本) comes with the app in traditional and simplified characters. The search knows the books in 15 languages, so you can type 約翰福音 3:16 or Juan 3:16.')],
      [t('Liturgi dan teks', 'Liturgy and text'),
        t('Siapkan bacaan bersama, doa, dan pengumuman. Bagi teks panjang untuk ruang siaran yang lebih sempit. Periksa ejaan sebelum tayang.',
          'Prepare readings, prayers and announcements. Split long text to fit the broadcast layout. Check spelling before the service.')],
      [t('Materi khotbah', 'Sermon slides'),
        t('Pilih materi dari pustaka atau impor presentasi. Lihat panduan untuk <a href="#canva">Canva</a>, <a href="#drive">Google Drive</a>, <a href="#pptx">PowerPoint</a>, dan <a href="#pdf">PDF</a>.',
          'Select a presentation in the library or import one. See instructions for <a href="#canva">Canva</a>, <a href="#drive">Google Drive</a>, <a href="#pptx">PowerPoint</a> and <a href="#pdf">PDF</a>.')]
    ]],
    ['impor', 'download', t('Pindah dari aplikasi lain', 'Moving from another program'), [
      ['ProPresenter 7',
        t(`Impor satu pustaka sekaligus: lagu, presentasi, tampilan, dan playlist. Pustaka ini menggantikan isi myPresenter, jadi lakukan paling awal. <a href="${guideHome.id}pindah-dari-propresenter/">Lihat apa yang sama dan apa yang berbeda</a>.`,
          `Import a full library at once: songs, presentations, looks and playlists. It replaces the library in myPresenter, so do this first. <a href="${guideHome.en}from-propresenter/">See what stays the same and what is different</a>.`)],
      [t('Berkas .pro dan .pro6', '.pro and .pro6 files'),
        t('Tambahkan lagu dari berkas ProPresenter 7 dan ProPresenter 6 satu per satu. Lirik, grup, dan urutannya ikut masuk, juga dalam aksara Mandarin, Jepang, dan Korea. Pustaka Anda tidak diganti.',
          'Add songs from single files of ProPresenter 7 and ProPresenter 6. The words, the groups and the arrangement come in, also in Chinese, Japanese and Korean. Your library is not replaced.')],
      ['OpenLP · EasyWorship · FreeShow',
        t(`Aplikasi mencari program ini di komputer Anda, juga OpenSong dan ProPresenter 6, lalu mengambil semua lagunya. Berkas OpenLyrics dan ChordPro juga dibaca. <a href="${guideHome.id}impor-lagu-dan-alkitab/">Lihat caranya</a>.`,
          `The app looks for these programs on your computer, and for OpenSong and ProPresenter 6, and takes over all songs. It also reads OpenLyrics and ChordPro files. <a href="${guideHome.en}import-songs-and-bibles/">See how</a>.`)],
      [t('Alkitab dari berkas', 'A Bible from a file'),
        t('Tambahkan terjemahan yang boleh dipakai gereja Anda dari berkas OSIS, Zefania, OpenSong, USFM, atau JSON.',
          'Add a translation that your church may use, from an OSIS, Zefania, OpenSong, USFM or JSON file.')]
    ]],
    ['segmen', 'music', t('Pemutaran, musik, dan hitung mundur', 'Playback, music and countdowns'), [
      [t('Urutan dan durasi', 'Order and timing'),
        t('Tekan Spasi untuk maju atau aktifkan pemutaran otomatis per segmen. Isi durasi khusus per gambar atau slide, tahan satu slide sampai operator siap, atau ulangi seluruh segmen.',
          'Press Space to advance or set a segment to play automatically. Set a duration for each slide, hold a slide or loop the segment.')],
      [t('Musik lintas kartu', 'Continuous music'),
        t('Pasang daftar putar pada segmen. Atur volume dan pengulangan musik secara terpisah. Pilih apakah musik harus lanjut, dijeda, atau hanya dijeda untuk video bersuara.',
          'Add a music playlist to a segment. Control its volume and repeat mode independently. Keep music playing, pause it on a card or pause only for videos with sound.')],
      [t('Logo dan hitung mundur', 'Logo and countdown'),
        t('Pertahankan logo atau hitung mundur sepanjang segmen. Pilih layar tujuan, geser posisi, dan ubah ukuran. Atur huruf penghitung waktu tanpa membuat video transparan.',
          'Keep a logo or a countdown visible throughout a segment. Select outputs, drag it into position and resize it. Style the built-in countdown without creating an alpha video.')],
      [t('Video dan audio', 'Video and audio'),
        t('Tandai awal dan akhir klip, tonton potongannya, lalu pilih tindakan saat video selesai. Pantau level suara selama tayangan.',
          'Mark the start and end of a clip, preview the selection and choose what happens at the end. Monitor audio levels during playback.')]
    ]],
    ['layar', 'layers', t('Tata letak dan kendali Live', 'Display layouts and live controls'), [
      [t('Preset per layar', 'Per-display presets'),
        t('Atur teks, posisi, ukuran, warna, bayangan, dan latar di pratinjau layar. Bandingkan semua output. Simpan sebagai preset untuk dipakai lagi atau sesuaikan satu kartu saja.',
          'Adjust type, position, size, colour, shadows and backgrounds in the display preview. Compare all outputs. Save a reusable preset or customise one card.')],
      [t('Monitor Stage', 'Stage monitor'),
        t('Letakkan teks saat ini, bagian berikutnya, jam, dan timer pembicara di satu monitor. Kirim pesan langsung ke tim di panggung tanpa menampilkannya kepada jemaat.',
          'Place current text, the next part, a clock and a speaker timer on one monitor. Send a private message to the stage team.')],
      [t('Saat ibadah', 'During the service'),
        t('Bedakan slide yang sedang tayang dan yang berikutnya. Gunakan ikon mata untuk menyembunyikan satu layar sampai diaktifkan lagi. Audio dan waktu tetap berjalan.',
          'See what is live and what comes next. Use the eye icon to hide one display until you restore it. Audio and timers keep running.')],
      [t('Kesiapan', 'Readiness'),
        t('Periksa file, font, kontras, teks yang keluar dari area aman, dan bagian yang tertutup masker LED. Lihat temuan isi dan status sistem, termasuk penerima output.',
          'Check files, fonts, contrast, text outside safe areas and LED mask overlap. Review content findings and system status, including output receivers.')]
    ]],
    ['codec', 'gpu', t('Codec video dan akselerasi GPU', 'Video codecs and GPU acceleration'), [
      ['macOS · Metal & VideoToolbox',
        t('Mac memakai Metal untuk menggambar setiap layar dan VideoToolbox untuk dekode video yang kompatibel. Satu pemasang Universal memuat versi Apple silicon dan Intel.',
          'Mac uses Metal to render each display and VideoToolbox to decode compatible video. One Universal installer includes both Apple silicon and Intel versions.')],
      ['H.264 / AVC',
        t('Pada GPU dan driver yang mendukung Vulkan Video, <a href="https://docs.rs/gpu-video/0.5.0/gpu_video/">gpu-video</a> mendekode H.264 8-bit 4:2:0 yang kompatibel ke tekstur NV12. Dengan jalur ini, frame hasil decode tetap di memori GPU sampai proses komposisi.',
          'On a compatible GPU and driver, <a href="https://docs.rs/gpu-video/0.5.0/gpu_video/">gpu-video</a> uses Vulkan Video to decode supported 8-bit 4:2:0 H.264 into NV12 textures. Decoded frames stay in GPU memory through composition.')],
      ['H.265 / HEVC',
        t('FFmpeg dapat memakai NVIDIA NVDEC untuk profil Main dan Main10 jika decoder tersedia. Dukungan bergantung pada GPU, driver, dan paket FFmpeg. Jalur ini dapat memindahkan data melalui RAM.',
          'FFmpeg can use NVIDIA NVDEC for Main and Main10 when the decoder is available. Support depends on the GPU, driver and FFmpeg build. This path can transfer data through system memory.')],
      ['Hap Alpha',
        t('Untuk overlay MOV <a href="https://hap.video/">Hap5</a> yang kompatibel, blok tekstur BC3 langsung diunggah ke GPU. Jalur ini memerlukan dukungan BC, dimensi kelipatan empat, dan maksimal 9.437.184 piksel.',
          'For compatible <a href="https://hap.video/">Hap5</a> MOV overlays, the engine uploads BC3 texture blocks directly to the GPU. This path requires BC support, dimensions divisible by four and at most 9,437,184 pixels.')],
      ['FFmpeg',
        t('FFmpeg memisahkan audio dan video serta menangani format lain yang didukung paket. Jika akselerasi gagal saat membuka klip, engine mencoba decoder perangkat lunak. Uji setiap materi pada PC yang akan menayangkannya.',
          'FFmpeg separates audio and video and handles other formats supported by the installed build. If hardware decoding fails on startup, the engine tries software decoding. Test your clips on the presentation PC.')]
    ]],
    ['ndi', 'broadcast', t('Layar fisik, NDI®, SDI, OMT, dan audio', 'Displays, NDI®, SDI, OMT and audio'), [
      [t('Output lokal', 'Local display'),
        t('Hubungkan layar Audience, proyektor, atau monitor Stage ke PC Windows atau Mac. Tentukan tujuan dan tata letak tiap output di myPresenter.',
          'Connect the Audience screen, projector or Stage monitor to a Windows PC or Mac. Assign a destination and layout to each output in myPresenter.')],
      ['NDI® 6',
        t('Kirim output sebagai sumber NDI bernama melalui jaringan produksi. Pilih sumber itu di vMix atau OBS dengan penerima NDI yang sesuai. Pengiriman memerlukan runtime NDI. Periksa gambar, audio, dan kapasitas jaringan saat gladi.',
          'Send each output as a named NDI source over the production network. Select the source in vMix or OBS with a compatible NDI receiver. Sending requires the NDI runtime. Check picture, sound and network capacity at rehearsal.')],
      [t('Transparansi', 'Transparency'),
        t('Untuk lower third, pilih alpha lurus atau premultiplied sesuai mixer. Jalur NDI memakai UYVA untuk transparansi dan UYVY untuk gambar penuh tanpa transparansi.',
          'For lower thirds, select straight or premultiplied alpha to match the mixer. The NDI path uses UYVA for transparency and UYVY for opaque frames.')],
      [t('Switcher video', 'Video switcher'),
        t('Lewat HDMI, lirik tampil di atas hijau atau hitam untuk switcher seperti ATEM Mini. Lewat kartu DeckLink atau UltraStudio, lirik dan key-nya keluar di dua konektor SDI.',
          'Over HDMI, the lyrics show on green or black for a switcher such as an ATEM Mini. A DeckLink or UltraStudio card sends the lyrics and their key on two SDI connectors.')],
      ['OMT',
        t('Open Media Transport menyediakan output jaringan dengan codec VMX untuk gambar tanpa alpha. Resolusi yang dapat diatur hingga 3840 × 2160. Laju frame yang tercapai bergantung pada perangkat dan beban kerja.',
          'Open Media Transport sends opaque video with the VMX codec. Select a resolution up to 3840 × 2160. Actual frame rate depends on hardware and workload.')],
      ['Audio',
        t('Audio lokal memakai WASAPI di Windows dan Core Audio di Mac. Jalur audio jaringan memakai stereo 48 kHz dengan sampel float 32-bit planar dan penanda waktu.',
          'Local audio uses WASAPI on Windows and Core Audio on Mac. Network audio uses timestamped 48 kHz stereo blocks with planar 32-bit float samples.')]
    ]],
    ['alat', 'camera', t('Kamera, MIDI, OSC, dan Stream Deck', 'Cameras, MIDI, OSC and Stream Deck'), [
      [t('Kamera di belakang lirik', 'A camera behind the lyrics'),
        t('Pakai kamera USB, alat capture HDMI, atau sumber NDI sebagai latar lagu. Jika gambarnya berhenti, latar otomatis lagu itu menggantikannya.',
          'Use a USB camera, an HDMI capture device or an NDI source as the background of a song. If its picture stops, the automatic background of the song takes its place.')],
      ['MIDI',
        t('Ganti slide dengan pedal, pad, atau keyboard MIDI. Tekan tombolnya sekali di Pengaturan, lalu pilih tugasnya, misalnya menuju refrain atau mengosongkan layar.',
          'Change slides with a MIDI pedal, pad or keyboard. Press its key once in Settings and choose what it does, such as going to the chorus or clearing the screens.')],
      ['OSC',
        t('QLab, TouchOSC, dan program lain di jaringan yang sama bisa mengganti slide dengan pesan OSC.',
          'QLab, TouchOSC and other programs on the same network can change slides with OSC messages.')],
      ['Stream Deck',
        t('Modul untuk Bitfocus Companion memberi Stream Deck kendali tayangan. Tombolnya menunjukkan judul dan slide yang sedang tayang. <a href="https://github.com/blackshrub/myPresenter/releases/latest">Unduh modulnya</a>.',
          'A module for Bitfocus Companion puts the live controls on a Stream Deck. Its keys show the title and the slide on air. <a href="https://github.com/blackshrub/myPresenter/releases/latest">Download the module</a>.')]
    ]],
    ['pembicara', 'slides', t('myPresenter Remote untuk pembicara', 'myPresenter Remote for speakers'), [
      [t('Tautan atau kode QR', 'Link or QR code'),
        t('Di myPlan, buat undangan dari kartu khotbah. Pembicara membuka tautan di ponsel, mengirim materi, dan mengusulkan posisi video atau durasi khotbah.',
          'Create an invitation on the sermon card in myPlan. The speaker can open the link on a phone, send slides and suggest a video position or speaking time.')],
      [t('Dari Siaga ke Live', 'From standby to Live'),
        t('Pembicara bisa berlatih sebelum ibadah. Saat ibadah, kendali slide dari ponsel menunggu operator menayangkan kartu pembicara. Materi dikunci saat tayang.',
          'The speaker can rehearse before the service. During the service, slide control on the phone waits for the operator to put the speaker’s card on air. The material locks while it is live.')]
    ]],
    ['perencanaan', 'list', t('myPlan dan koordinasi tim', 'Planning with myPlan'), [
      [t('Rundown dan templat', 'Rundowns and templates'),
        t('Gunakan rundown ibadah rutin sebagai templat. Ubah jadwal, urutan, durasi, dan materi untuk ibadah yang sedang disiapkan.',
          'Use a rundown as a template for recurring services. Set the date, arrange the segments and adjust the timing for each card.')],
      [t('Materi dan catatan', 'Material and notes'),
        t('Hubungkan kartu dengan lagu atau presentasi dari pustaka booth. Tinjau lirik dan urutan lagu. Lampirkan file serta catatan untuk operator di kartu yang sesuai.',
          'Link a card to a song or presentation in the booth library. Review the lyrics and song order, then add files and operator notes to the card.')],
      [t('Sinkronisasi asinkron', 'Asynchronous sync'),
        t('Setelah terhubung pertama kali, tim bisa bekerja pada waktu berbeda. Saat booth luring, myPlan memakai katalog terakhir dan mengantrekan perubahan yang diterima server. Jika dua orang mengubah kolom yang sama, tinjau kedua versi sebelum memilih.',
          'After the first connection, teams can work at different times. While the booth is offline, myPlan uses the last synced catalogue and queues changes received by the server. If two people edit the same field, review both versions before choosing.')],
      [t('Status kiriman', 'Delivery status'),
        t('“Rundown tersimpan” mengonfirmasi penyimpanan di myPlan. “Berkas diterima booth” mengonfirmasi file sudah sampai di myPresenter. Periksa materi yang dipakai kartu sebelum menayangkannya.',
          '“Rundown saved” confirms that myPlan saved the schedule. “Booth received the file” confirms delivery to myPresenter. Check which file the card uses before going live.')],
      [t('Cetak dan ekspor', 'Print and export'),
        t('Cetak rundown atau ekspor ke PDF atau CSV untuk tim yang memerlukan salinan jadwal, catatan, dan daftar file.',
          'Print the rundown or export a PDF or CSV with the schedule, notes and file names for the team.')]
    ]],
    ['pemulihan', 'restart', t('Cadangan dan pindah komputer', 'Backups and migration'), [
      ['myPresenter Sync',
        t('Periksa waktu cadangan terakhir di Kesiapan. Media di cloud hanya mencakup ibadah yang dipilih. Simpan salinan terpisah untuk pustaka media lengkap.',
          'Check the last confirmed backup in Readiness. Cloud media backups cover only the selected service. Keep a separate copy of your full media library.')],
      [t('Pindah komputer', 'Move to another computer'),
        t('Pindahkan pustaka melalui jaringan lokal, folder di drive eksternal, atau transfer cloud yang berlaku enam jam. Setelah pemulihan, periksa tujuan NDI, layar, dan perangkat audio.',
          'Transfer the library over your local network, in a folder on an external drive or through a six-hour cloud transfer. After restoring, check NDI destinations, displays and audio devices.')]
    ]],
    ['core', 'chip', t('Arsitektur engine dan kendali Web', 'Engine architecture and web control'), [
      [t('Core lokal', 'Local core'),
        t('Rust menjalankan satu acuan waktu untuk setiap frame. Decoder media, persiapan materi, penyimpanan, dan pengiriman NDI memiliki tugas terpisah. Pustaka lokal memakai SQLite dengan write-ahead log.',
          'The Rust core runs a single frame clock. Separate workers handle media decoding, preparation, storage and NDI delivery. The local library uses SQLite with write-ahead logging.')],
      [t('Render dan teks', 'Rendering and text'),
        t('wgpu memakai Metal di Mac serta DirectX 12 atau Vulkan di Windows. Parley menyusun teks. Engine menyimpan hasil render lapisan dalam cache dengan batas 48 entri dan 384 MiB.',
          'wgpu uses Metal on Mac and DirectX 12 or Vulkan on Windows. Parley lays out text. The engine caches rendered layers with limits of 48 entries and 384 MiB.')],
      [t('Pratinjau', 'Previews'),
        t('Di PC operator, pratinjau kecil lewat memori bersama. Untuk Web, worker memperkecil dan mengirim pratinjau JPEG terbaru. Kualitas pratinjau terpisah dari resolusi layar fisik.',
          'On the operator PC, small previews travel through shared memory. For web control, a worker scales and sends the most recent JPEG preview. Preview quality is independent of display resolution.')],
      ['Windows · Mac · Web',
        t('Windows, Mac, dan browser memakai antarmuka Flutter yang sama. Satu browser memegang kendali jarak jauh pada satu waktu. Browser lain dapat memantau. PC operator tetap memegang kendali lokal.',
          'Windows, Mac and the browser share one Flutter interface. One browser at a time holds remote control. Other browsers can monitor the show. The booth PC retains local control.')]
    ]]
  ]
}

export function questions(t, { trial, download, version, compare, guide, repository }) {
  const install = download
    ? t(`<a href="${download}">Unduh myPresenter</a> untuk Windows atau Mac.`,
      `<a href="${download}">Download myPresenter</a> for Windows or Mac.`)
    : t('Minta installer dari tim multimedia.', 'Ask your media team for the installer.')
  return [
    [t('Apakah myPresenter gratis dan open source?', 'Is myPresenter free and open source?'),
      t(`Ya. Aplikasinya gratis untuk Windows dan Mac, tanpa langganan dan tanpa batas jumlah komputer. <a href="${repository}">Kode sumbernya ada di GitHub</a> dengan lisensi GPL-3.0. GKBJ Taman Kencana, gereja di Jakarta, membuatnya untuk ibadahnya sendiri.`,
        `Yes. The app is free for Windows and Mac, without a subscription and on as many computers as you need. <a href="${repository}">Its source code is on GitHub</a> under the GPL-3.0 licence. GKBJ Taman Kencana, a church in Jakarta, makes it for its own services.`)],
    [t('Bisakah myPresenter menggantikan ProPresenter atau EasyWorship?', 'Is myPresenter an alternative to ProPresenter or EasyWorship?'),
      t(`Bisa, untuk lirik, ayat, slide khotbah, dan video di layar jemaat, panggung, dan siaran. myPresenter juga <a href="${guide}pindah-dari-propresenter/">mengimpor pustaka ProPresenter 7</a>, berkas .pro dan .pro6 satu per satu, dan <a href="${guide}impor-lagu-dan-alkitab/">lagu dari EasyWorship, OpenLP, dan FreeShow</a>. Semuanya gratis. <a href="${compare}">Lihat apa yang kami kerjakan lebih baik</a>, juga dibandingkan dengan FreeShow dan OpenLP.`,
        `Yes, for lyrics, Scripture, sermon slides and video on the room, stage and stream screens. myPresenter also <a href="${guide}from-propresenter/">imports a ProPresenter 7 library</a>, single .pro and .pro6 files, and <a href="${guide}import-songs-and-bibles/">the songs of EasyWorship, OpenLP and FreeShow</a>. All of it is free. <a href="${compare}">See what we do better</a>, also compared with FreeShow and OpenLP.`)],
    [t('Bisakah dipakai untuk ibadah berbahasa Mandarin atau bahasa lain?', 'Can we use it for a service in Chinese or another language?'),
      t('Bisa. Lagu dapat ditulis dalam 37 bahasa, dengan terjemahan di bawah setiap baris. Union Version (和合本) tersedia dalam aksara tradisional dan sederhana, dan terjemahan Alkitab lain bisa ditambahkan dari berkas. Tombol dan panduannya tersedia dalam bahasa Indonesia dan Inggris.',
        'Yes. Songs can be in 37 languages, with a translation under each line. The Chinese Union Version (和合本) comes in traditional and simplified characters, and you can add other Bible translations from a file. The buttons and the guide are in English and Indonesian.')],
    [t('Bisakah pembicara memindahkan slide dari ponselnya?', 'Can speakers move the slides from their own phone?'),
      t(`Bisa, dengan myPresenter Remote. Pembicara membuka kode 4 karakter di aplikasi Android atau iPhone, atau langsung di browser, tanpa akun. Remote bekerja lewat internet dan hanya memindahkan slide pembicara itu, saat gilirannya. ${remoteLinks('id')}.`,
        `Yes, with myPresenter Remote. The speaker opens a 4-character code in the app for Android or iPhone, or straight in the browser, without an account. Remote works over the internet and moves only the slides of that speaker, on their turn. ${remoteLinks('en')}.`)],
    [t('Apakah myPresenter bekerja dengan OBS dan vMix?', 'Does myPresenter work with OBS and vMix?'),
      t(`Ya. myPresenter mengirim lirik dengan latar transparan lewat NDI, dan OBS atau vMix meletakkannya di atas gambar kamera. <a href="${guide}lirik-di-obs-dan-vmix/">Ikuti langkahnya</a>. Siaran dan rekaman tetap dikerjakan OBS atau vMix.`,
        `Yes. myPresenter sends the lyrics over NDI with a transparent background, and OBS or vMix puts them over the camera picture. <a href="${guide}lyrics-in-obs-and-vmix/">Follow the steps</a>. OBS or vMix still does the streaming and recording.`)],
    [t('Bagaimana mulai memakai myPresenter?', 'How do I get started?'),
      t(`<a href="${trial}">Coba simulasi ibadah</a> di browser tanpa akun. ${install} Pasang aplikasi di komputer booth. Hubungkan layar dan siapkan rundown. Buka <strong>Kesiapan</strong> dan uji tiap output sebelum ibadah.`,
        `<a href="${trial}">Try a sample service</a> in your browser without an account. ${install} Install the app on the booth computer. Connect the displays and prepare a rundown. Open <strong>Readiness</strong> and test each output before the service.`)],
    [t('Bagaimana cara memperbarui aplikasi?', 'How do I update the app?'),
      t('Pasang sekali di Windows 10/11 x64 atau macOS 13 ke atas. Satu pemasang Mac mendukung Apple silicon dan Intel. Aplikasi mengunduh dan memverifikasi pembaruan otomatis. Saat tidak Live, pilih <strong>Mulai ulang untuk memperbarui</strong>. Untuk memeriksa sekarang, buka <strong>Pengaturan → Pembaruan</strong>.',
        'Install once on Windows 10/11 x64 or macOS 13 and later. One Mac installer supports Apple silicon and Intel. The app downloads and verifies updates automatically. When the service is over, select <strong>Restart to update</strong>. To check now, open <strong>Settings → Updates</strong>.')],
    [t('Bagaimana cara mengendalikan tayangan dari browser?', 'How do I control the show from a browser?'),
      t('Di komputer booth, buka <strong>Pengaturan → Akses booth</strong>. Izinkan akses jarak jauh. Masukkan ID dan kode akses di <a href="https://presenter.gkbj.org/">myPresenter Web</a>. Jika operator mengizinkan kendali browser, pilih <strong>Pantau → Ambil kendali browser</strong>. Hanya satu browser yang dapat mengendalikan tayangan pada satu waktu. Komputer booth harus tetap terhubung.',
        'On the booth computer, open <strong>Settings → Booth access</strong>. Allow remote access. Enter the access ID and passcode in <a href="https://presenter.gkbj.org/">myPresenter Web</a>. If the operator allows browser control, select <strong>Monitoring → Take browser control</strong>. One browser can control the show at a time. Keep the booth computer connected.')],
    [t('Bagaimana jika internet terputus?', 'What happens if internet access drops?'),
      t('Aplikasi Windows dan Mac tetap bisa menayangkan materi yang sudah tersimpan di komputer. Kendali Web, sinkronisasi myPlan, dan layanan daring memerlukan koneksi. NDI dan OMT menggunakan jaringan produksi. Pastikan jaringan itu tetap aktif.',
        'Windows and Mac can present material already saved to the computer. Web control, myPlan sync and online services need a connection. Keep the production network running for NDI and OMT.')],
    [t('Apakah perlu tiga layar atau kartu grafis khusus?', 'Do I need three displays or a dedicated GPU?'),
      t('Mulai dengan Audience. Tambahkan Stage atau Broadcast sesuai kebutuhan. Renderer memerlukan GPU dan driver yang kompatibel. Akselerasi video bergantung pada codec dan perangkat. Uji resolusi, laju frame, dan aplikasi mixer yang akan dipakai bersamaan.',
        'Start with the Audience screen. Add a Stage monitor or Broadcast output as needed. The renderer requires a compatible GPU and driver. Video acceleration depends on the codec and hardware. Rehearse with your target resolution, frame rate and mixing software running together.')],
    [t('Siapa yang bisa memakai myPlan?', 'Who can use myPlan?'),
      t('Penanggung jawab ibadah yang mendapat akses dari admin gereja dapat masuk ke <a href="https://plan.gkbj.org/">myPlan</a> dengan nomor ponsel terdaftar dan kode verifikasi. Pilih booth tujuan, lalu periksa status penerimaan rundown dan file. Menyusun rundown tidak menayangkan slide secara otomatis.',
        'Service planners with access from the church administrator can sign in to <a href="https://plan.gkbj.org/">myPlan</a> with their registered mobile number and verification code. Select the booth and check that it received the rundown and files. Editing the rundown does not put a slide on air.')]
  ]
}

export function ministryApps(t, home) {
  return [
    {
      name: 'myGKBJ', url: 'https://mygkbj.gkbj.org/', logo: 'mygkbj.png',
      text: t('Daftarkan pengunjung baru lewat tablet dan lihat pola kehadiran jemaat.',
        'Welcome new visitors, check people in and see attendance trends.')
    },
    {
      name: 'myPastoral', url: 'https://mypastoral.gkbj.org/', logo: 'mypastoral.svg',
      text: t('Lihat siapa yang perlu dihubungi dan pantau beban kerja tim pastoral.',
        'See who needs a follow-up and track your pastoral team’s workload.')
    },
    {
      name: 'myLapor', url: 'https://mylapor.gkbj.org/', logo: 'mylapor.svg',
      text: t('Teruskan laporan ke petugas, atur tenggat, dan periksa foto hasil perbaikan.',
        'Assign issues, set deadlines and check repairs with before and after photos.')
    },
    {
      name: 'myPresenter', url: home, logo: 'icon-256.png',
      text: t('Susun rundown di myPlan, lalu tayangkan lirik, ayat, dan video ke tiap layar.',
        'Prepare the rundown in myPlan, then present lyrics, Scripture and video on every screen.')
    }
  ]
}
