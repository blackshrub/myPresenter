// Common operator tasks on the Web build, each with the most steps it may take. A step is one click,
// key or typed entry. When a change makes a task take more steps, tools/qa/run fails: shorten the flow,
// or raise the budget here on purpose and give the reason in the commit. The labels are the Indonesian
// ones of the test library. The tasks share one core and run in this order.
export default [
  {
    name: 'start', task: 'Open the Web app until the service slides show (the first frame and slides columns)',
    budget: 0, steps: [],
  },
  {
    name: 'speaker-name', task: 'Open the speaker name preview before the first cue', budget: 2,
    steps: ['clickl', 'Alat Live.', 'clickl', 'Nama pembicara atau pokok khotbah.',
      'expect', 'Simpan draf.', 'expect', 'Tayangkan di Broadcast'],
    after: ['key', 'Escape'],
  },
  {
    name: 'verse', task: 'Show a verse on the screens from Live', budget: 4,
    steps: ['key', 'Control+k', 'focus', 'Cari', 'type', 'Yoh 3:17', 'expect', 'Alkitab · TB · 1 ayat', 'key', 'Enter',
      'expect', 'Yohanes 3:17 (TB), Ayat', 'key', 'Space', 'expect', 'Layar jemaat seperti yang tayang Sebab Allah mengutus'],
  },
  {
    name: 'message', task: 'Show a ready message on Stage', budget: 2,
    steps: ['key', 'm', 'clickl', '5 menit lagi. Menampilkan pesan ini', 'expect', 'Pesan: 5 menit lagi'],
    after: ['key', 'Escape', 'key', 'F6'],
  },
  {
    name: 'standby', task: 'Show the logo, or a black screen, on the screens', budget: 1,
    steps: ['key', 'F7', 'expect', 'Tampilkan kembali'],
    after: ['key', 'Space', 'expect', 'Lanjut. Menayangkan'],
  },
  {
    name: 'two-songs', task: 'Add two songs, one after the other, from a panel that stays open', budget: 6,
    steps: ['key', 'F12', 'expect', 'Detail ibadah', 'wait', '300', 'clickl', 'Tambah ke Praise & Worship', 'wait', '600',
      'type', 'Kau Rajaku', 'wait', '900', 'key', 'Enter', 'expect', 'Kau Rajaku ditambahkan ke rundown',
      'type', 'Lahir di hatiku', 'wait', '900', 'key', 'Enter', 'expect', 'Lahir di hatiku ditambahkan ke rundown'],
    after: ['key', 'Escape', 'key', 'Escape', 'key', 'F12'],
  },
  {
    name: 'song-list', task: 'Add the songs of a list pasted from a chat', budget: 5,
    steps: ['key', 'F12', 'expect', 'Detail ibadah', 'wait', '300', 'clickl', 'Tambah ke Praise & Worship', 'clickl', 'Tempel daftar lagu',
      'focus', 'Daftar lagu', 'type', 'Kau Rajaku\nHai Dunia Gembiralah', 'clickl', 'Tambah 2 lagu ke', 'expect', '2 lagu ditambahkan ke Praise & Worship'],
    after: ['key', 'F12'],
  },
  {
    name: 'new-song', task: 'Make a song that is not in the library from a pasted list, then add the list', budget: 9,
    steps: ['key', 'F12', 'expect', 'Detail ibadah', 'wait', '300', 'clickl', 'Tambah ke Praise & Worship', 'clickl', 'Tempel daftar lagu',
      'focus', 'Daftar lagu', 'type', 'Lagu Baru QA\nKau Rajaku', 'clickl', 'Buat lagu · Lagu Baru QA', 'focus', 'Lirik',
      'type', 'Bait satu lagu baru', 'clickl', 'Olah lirik', 'clickl', 'Simpan di Lagu', 'clickl', 'Tambah 2 lagu ke',
      'expect', '2 lagu ditambahkan ke Praise & Worship'],
    after: ['key', 'F12'],
  },
  {
    name: 'song-motion', task: 'Choose a mood for a song card and save it without changing the preset', budget: 8,
    steps: ['key', 'F12', 'expect', 'Detail ibadah', 'clickl', 'Hai Dunia Gembiralah, Lirik', 'clickl', 'Ubah lirik.',
      'expect', 'Olah lirik', 'clickl', 'Atur tata letak kartu ini', 'clickl', 'Animasi lirik ·', 'expect', 'Cara lirik muncul',
      'expect', 'Latar dan animasi untuk: Kartu lagu ini · Layar jemaat',
      'clickl', 'Cara lirik muncul:', 'expect', 'Ikuti suasana', 'clickl', 'Penyembahan intim', 'expect', 'Cara lirik muncul: Penyembahan intim',
      'clickl', 'Simpan ke kartu. Menyimpan', 'expect', 'Tampilan tersimpan'],
    after: ['clickl', 'Kembali ke rundown', 'expect', 'Hai Dunia Gembiralah, Lirik', 'key', 'F12'],
  },
  {
    name: 'song-background', task: 'Change the audience background from a song card and confirm the saved choice', budget: 5, // a long list: find one by name
    steps: ['key', 'F12', 'expect', 'Detail ibadah', 'clickl', 'Hai Dunia Gembiralah, Lirik',
      'clickl', 'Latar. Membuka semua latar', 'expect', 'Semua latar', 'wait', '300', 'type', 'tirai salib', 'clickl', 'Salib di tirai',
      'expect', 'Latar · Salib di tirai'],
    after: ['key', 'F12'],
  },
  {
    name: 'live-background', task: 'Choose another background for a song from Live, with the slides in view', budget: 3,
    steps: ['clickl', 'Hai Dunia Gembiralah, Lirik', 'clickl', 'Membuka semua latar di samping', 'expect', 'Buat latar',
      'clickl', 'Mahkota duri', 'expect', 'Mahkota duri Dipakai sekarang'],
    after: ['key', 'Escape', 'key', 'Escape', 'key', 'Control+l'],
  },
  {
    name: 'song-gallery', task: 'Find a built-in background without opening a song card', budget: 4,
    steps: ['key', 'F12', 'clickl', 'Pustaka', 'clickl', 'Latar. Hanya', 'expect', 'Semua latar',
      'focus', 'Cari latar', 'type', 'duri gravir', 'expect', 'Gravir duri'],
    after: ['key', 'F12'],
  },
  {
    name: 'make-background', task: 'Make a background of your own from the one that is shown and keep it', budget: 5,
    steps: ['key', 'F12', 'clickl', 'Pustaka', 'clickl', 'Latar. Hanya', 'clickl', 'Buat latar. Membuka', 'expect', 'Variasi. Menampilkan',
      'clickl', 'Simpan (Ctrl+S)', 'expect', 'Tersimpan'],
    after: ['key', 'Escape', 'expect', 'Buatan gereja'],
  },
];
