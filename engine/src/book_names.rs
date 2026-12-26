//! The names of the 66 books in the languages of other churches, with the short forms people type. The first name
//! of a book is the one we show; the languages of [`crate::bible::BOOKS`] (Indonesian and English) come before these.

/// Language and its books, in order: books are split with "|", the names of one book with "=".
pub const NAMES: [(&str, &str); 14] = [
    ("es", "\
        Génesis=Gn|Éxodo=Ex|Levítico=Lv|Números=Nm|Deuteronomio=Dt|Josué|Jueces=Jue|Rut=Rt|1 Samuel=1 S|2 Samuel=2 S|\
        1 Reyes=1 R|2 Reyes=2 R|1 Crónicas=1 Cr|2 Crónicas=2 Cr|Esdras|Nehemías|Ester|Job|Salmos=Sal=Sl|Proverbios=Pr|\
        Eclesiastés=Ec|Cantares=Cantar de los Cantares=Cnt|Isaías|Jeremías=Jer|Lamentaciones=Lm|Ezequiel=Ez|Daniel=Dn|\
        Oseas=Os|Joel=Jl|Amós|Abdías|Jonás|Miqueas|Nahúm|Habacuc|Sofonías|Hageo=Ageo|Zacarías|Malaquías|\
        Mateo=Mt=San Mateo|Marcos=Mc=San Marcos|Lucas=Lc=San Lucas|Juan=San Juan|Hechos=Hch=Hechos de los Apóstoles|\
        Romanos=Ro|1 Corintios=1 Co|2 Corintios=2 Co|Gálatas=Gá|Efesios=Ef|Filipenses=Fil|Colosenses=Col|\
        1 Tesalonicenses=1 Ts|2 Tesalonicenses=2 Ts|1 Timoteo=1 Ti|2 Timoteo=2 Ti|Tito|Filemón=Flm|Hebreos=He|\
        Santiago=Stg|1 Pedro=1 P|2 Pedro=2 P|1 Juan=1 Jn|2 Juan=2 Jn|3 Juan=3 Jn|Judas|Apocalipsis=Ap"),
    ("pt", "\
        Gênesis=Génesis=Gn|Êxodo=Ex|Levítico=Lv|Números=Nm|Deuteronômio=Deuteronómio=Dt|Josué=Js|Juízes=Jz|Rute=Rt|\
        1 Samuel=1 Sm|2 Samuel=2 Sm|1 Reis=1 Rs|2 Reis=2 Rs|1 Crônicas=1 Crónicas=1 Cr|2 Crônicas=2 Crónicas=2 Cr|\
        Esdras=Ed|Neemias=Ne|Ester=Et|Jó|Salmos=Sl|Provérbios=Pv|Eclesiastes=Ec|\
        Cânticos=Cantares=Cântico dos Cânticos=Ct|Isaías|Jeremias=Jr|Lamentações=Lm|Ezequiel=Ez|Daniel=Dn|\
        Oseias=Oséias=Os|Joel=Jl|Amós|Obadias|Jonas|Miqueias=Miquéias=Mq|Naum|Habacuque=Hc|Sofonias|Ageu|Zacarias|\
        Malaquias|Mateus=Mt|Marcos=Mc|Lucas=Lc|João|Atos=Actos=Atos dos Apóstolos|Romanos=Rm|1 Coríntios=1 Co|\
        2 Coríntios=2 Co|Gálatas=Gl|Efésios=Ef|Filipenses=Fp|Colossenses=Cl|1 Tessalonicenses=1 Ts|\
        2 Tessalonicenses=2 Ts|1 Timóteo=1 Tm|2 Timóteo=2 Tm|Tito=Tt|Filemom=Filémon=Fm|Hebreus=Hb|Tiago=Tg|\
        1 Pedro=1 Pe|2 Pedro=2 Pe|1 João=1 Jo|2 João=2 Jo|3 João=3 Jo|Judas=Jd|Apocalipse=Ap"),
    ("fr", "\
        Genèse=Gn|Exode=Ex|Lévitique=Lv|Nombres=Nb|Deutéronome=Dt|Josué|Juges=Jg|Ruth|1 Samuel=1 S|2 Samuel=2 S|\
        1 Rois=1 R|2 Rois=2 R|1 Chroniques=1 Ch|2 Chroniques=2 Ch|Esdras|Néhémie|Esther|Job|Psaumes=Ps|Proverbes=Pr|\
        Ecclésiaste=Qohéleth=Ec|Cantique=Cantique des Cantiques=Ct|Ésaïe=Isaïe=És|Jérémie=Jr|Lamentations=Lm|\
        Ézéchiel=Éz|Daniel=Dn|Osée=Os|Joël=Jl|Amos|Abdias|Jonas|Michée|Nahum=Nahoum|Habacuc=Habaquq|Sophonie|Aggée|\
        Zacharie|Malachie|Matthieu=Mt|Marc=Mc|Luc=Lc|Jean=Jn|Actes=Ac=Actes des Apôtres|Romains=Rm|1 Corinthiens=1 Co|\
        2 Corinthiens=2 Co|Galates=Ga|Éphésiens=Ép|Philippiens=Ph|Colossiens=Col|1 Thessaloniciens=1 Th|\
        2 Thessaloniciens=2 Th|1 Timothée=1 Tm|2 Timothée=2 Tm|Tite=Tt|Philémon=Phm|Hébreux=Hé|Jacques=Jc|1 Pierre=1 P|\
        2 Pierre=2 P|1 Jean=1 Jn|2 Jean=2 Jn|3 Jean=3 Jn|Jude|Apocalypse=Ap"),
    ("de", "\
        1. Mose=Genesis|2. Mose=Exodus|3. Mose=Levitikus|4. Mose=Numeri|5. Mose=Deuteronomium|Josua|Richter=Ri|Rut=Ruth|\
        1. Samuel=1. Sam|2. Samuel=2. Sam|1. Könige=1. Kön=1. Koenige|2. Könige=2. Kön=2. Koenige|1. Chronik=1. Chr|\
        2. Chronik=2. Chr|Esra|Nehemia|Ester=Esther|Hiob=Ijob|Psalmen=Psalm=Ps|Sprüche=Sprichwörter=Spr=Sprueche|\
        Prediger=Kohelet=Pred|Hoheslied=Hohelied=Hld|Jesaja=Jes|Jeremia=Jer|Klagelieder=Klgl|Hesekiel=Ezechiel=Hes|\
        Daniel|Hosea|Joel|Amos|Obadja|Jona|Micha|Nahum|Habakuk|Zefanja=Zephanja|Haggai|Sacharja|Maleachi|\
        Matthäus=Mt=Matthaeus|Markus=Mk|Lukas=Lk|Johannes=Joh|Apostelgeschichte=Apg|Römer=Röm=Roemer|\
        1. Korinther=1. Kor|2. Korinther=2. Kor|Galater|Epheser=Eph|Philipper=Phil|Kolosser=Kol|\
        1. Thessalonicher=1. Thess|2. Thessalonicher=2. Thess|1. Timotheus=1. Tim|2. Timotheus=2. Tim|Titus|\
        Philemon=Phlm|Hebräer=Hebr=Hebraeer|Jakobus=Jak|1. Petrus=1. Petr|2. Petrus=2. Petr|1. Johannes=1. Joh|\
        2. Johannes=2. Joh|3. Johannes=3. Joh|Judas|Offenbarung=Offb"),
    ("nl", "\
        Genesis=Gen|Exodus=Ex|Leviticus=Lev|Numeri=Num|Deuteronomium=Deut|Jozua|Richteren=Rechters=Richtere|Ruth|\
        1 Samuël=1 Sam|2 Samuël=2 Sam|1 Koningen=1 Kon|2 Koningen=2 Kon|1 Kronieken=1 Kron|2 Kronieken=2 Kron|Ezra|\
        Nehemia|Esther=Ester|Job|Psalmen=Psalm=Ps|Spreuken=Spr|Prediker=Pred|Hooglied=Hoogl|Jesaja=Jes|Jeremia=Jer|\
        Klaagliederen=Klaagl|Ezechiël=Ez|Daniël|Hosea|Joël|Amos|Obadja|Jona|Micha|Nahum|Habakuk|Zefanja|Haggaï|Zacharia|\
        Maleachi|Mattheüs=Matteüs=Mt|Markus=Marcus=Mk|Lukas=Lucas=Lk|Johannes=Joh|Handelingen=Hand|Romeinen=Rom|\
        1 Korinthe=1 Korintiërs=1 Korinthiërs=1 Kor|2 Korinthe=2 Korintiërs=2 Korinthiërs=2 Kor|Galaten=Gal|\
        Efeze=Efeziërs=Ef|Filippenzen=Fil|Kolossenzen=Kol|1 Thessalonicenzen=1 Tessalonicenzen=1 Thess|\
        2 Thessalonicenzen=2 Tessalonicenzen=2 Thess|1 Timotheüs=1 Timoteüs=1 Tim|2 Timotheüs=2 Timoteüs=2 Tim|Titus|\
        Filemon|Hebreeën=Hebr|Jakobus=Jak|1 Petrus=1 Petr|2 Petrus=2 Petr|1 Johannes=1 Joh|2 Johannes=2 Joh|\
        3 Johannes=3 Joh|Judas|Openbaring=Openb=Op"),
    ("it", "\
        Genesi=Gn|Esodo=Es|Levitico=Lv|Numeri=Nm|Deuteronomio=Dt|Giosuè=Gs|Giudici=Gdc|Rut|1 Samuele=1 Sam|\
        2 Samuele=2 Sam|1 Re|2 Re|1 Cronache=1 Cr|2 Cronache=2 Cr|Esdra|Neemia|Ester|Giobbe=Gb|Salmi=Sal|Proverbi=Pr|\
        Ecclesiaste=Qoelet=Ec|Cantico dei Cantici=Ct|Isaia|Geremia=Ger|Lamentazioni=Lam|Ezechiele=Ez|Daniele=Dn|Osea|\
        Gioele=Gl|Amos|Abdia|Giona|Michea|Naum=Nahum|Abacuc|Sofonia|Aggeo|Zaccaria|Malachia|Matteo=Mt|Marco=Mc|Luca=Lc|\
        Giovanni=Gv|Atti=Atti degli Apostoli|Romani=Rm|1 Corinzi=1 Cor|2 Corinzi=2 Cor|Galati=Gal|Efesini=Ef|\
        Filippesi=Fil|Colossesi=Col|1 Tessalonicesi=1 Ts|2 Tessalonicesi=2 Ts|1 Timoteo=1 Tm|2 Timoteo=2 Tm|Tito=Tt|\
        Filemone=Fm|Ebrei=Eb|Giacomo=Gc|1 Pietro=1 Pt|2 Pietro=2 Pt|1 Giovanni=1 Gv|2 Giovanni=2 Gv|3 Giovanni=3 Gv|\
        Giuda|Apocalisse=Ap"),
    ("zh", "\
        创世记=创|出埃及记=出|利未记=利|民数记=民|申命记=申|约书亚记=书|士师记=士|路得记=得|撒母耳记上=撒上|撒母耳记下=撒下|列王纪上=王上|列王纪下=王下|历代志上=代上|历代志下=代下|以斯拉记=拉|\
        尼希米记=尼|以斯帖记=斯|约伯记=伯|诗篇=诗|箴言=箴|传道书=传|雅歌=歌|以赛亚书=赛|耶利米书=耶|耶利米哀歌=哀|以西结书=结|但以理书=但|何西阿书=何|约珥书=珥|阿摩司书=摩|俄巴底亚书=俄|约拿书=拿|\
        弥迦书=弥|那鸿书=鸿|哈巴谷书=哈|西番雅书=番|哈该书=该|撒迦利亚书=亚|玛拉基书=玛|马太福音=太|马可福音=可|路加福音=路|约翰福音=约|使徒行传=徒|罗马书=罗|哥林多前书=林前=歌林多前书|\
        哥林多后书=林后=歌林多后书|加拉太书=加|以弗所书=弗|腓立比书=腓|歌罗西书=西|帖撒罗尼迦前书=帖前|帖撒罗尼迦后书=帖后|提摩太前书=提前|提摩太后书=提后|提多书=多|腓利门书=门|希伯来书=来|雅各书=雅|\
        彼得前书=彼前|彼得后书=彼后|约翰一书=约一=约翰壹书|约翰二书=约二=约翰贰书|约翰三书=约三=约翰叁书|犹大书=犹|启示录=启"),
    ("zh-Hant", "\
        創世記=創|出埃及記=出|利未記=利|民數記=民|申命記=申|約書亞記=書|士師記=士|路得記=得|撒母耳記上=撒上|撒母耳記下=撒下|列王紀上=王上|列王紀下=王下|歷代志上=代上|歷代志下=代下|以斯拉記=拉|\
        尼希米記=尼|以斯帖記=斯|約伯記=伯|詩篇=詩|箴言=箴|傳道書=傳|雅歌=歌|以賽亞書=賽|耶利米書=耶|耶利米哀歌=哀|以西結書=結|但以理書=但|何西阿書=何|約珥書=珥|阿摩司書=摩|俄巴底亞書=俄|約拿書=拿|\
        彌迦書=彌|那鴻書=鴻|哈巴谷書=哈|西番雅書=番|哈該書=該|撒迦利亞書=亞|瑪拉基書=瑪|馬太福音=太|馬可福音=可|路加福音=路|約翰福音=約|使徒行傳=徒|羅馬書=羅|哥林多前書=林前=歌林多前書|\
        哥林多後書=林後=歌林多後書|加拉太書=加|以弗所書=弗|腓立比書=腓|歌羅西書=西|帖撒羅尼迦前書=帖前|帖撒羅尼迦後書=帖後|提摩太前書=提前|提摩太後書=提後|提多書=多|腓利門書=門|希伯來書=來|雅各書=雅|\
        彼得前書=彼前|彼得後書=彼後|約翰一書=約一=約翰壹書|約翰二書=約二=約翰貳書|約翰三書=約三=約翰叁書|猶大書=猶|啟示錄=啟=啓示錄=啓"),
    ("ko", "\
        창세기=창|출애굽기=출=탈출기|레위기=레|민수기=민|신명기=신|여호수아=수|사사기=삿=판관기|룻기=룻|사무엘상=삼상|사무엘하=삼하|열왕기상=왕상|열왕기하=왕하|역대상=대상=역대기상|\
        역대하=대하=역대기하|에스라=스|느헤미야=느|에스더=에|욥기=욥|시편=시|잠언=잠|전도서=전|아가=아|이사야=사|예레미야=렘|예레미야애가=애=애가|에스겔=겔|다니엘=단|호세아=호|요엘=욜|아모스=암|\
        오바댜=옵|요나=욘|미가=미|나훔=나|하박국=합|스바냐=습|학개=학|스가랴=슥|말라기=말|마태복음=마|마가복음=막|누가복음=눅|요한복음=요|사도행전=행|로마서=롬|고린도전서=고전|고린도후서=고후|\
        갈라디아서=갈|에베소서=엡|빌립보서=빌|골로새서=골|데살로니가전서=살전|데살로니가후서=살후|디모데전서=딤전|디모데후서=딤후|디도서=딛|빌레몬서=몬|히브리서=히|야고보서=약|베드로전서=벧전|\
        베드로후서=벧후|요한일서=요일=요한1서|요한이서=요이=요한2서|요한삼서=요삼=요한3서|유다서=유|요한계시록=계=계시록"),
    ("ja", "\
        創世記=創|出エジプト記=出|レビ記=レビ|民数記=民|申命記=申|ヨシュア記=ヨシ|士師記=士|ルツ記=ルツ|サムエル記上=サムエル記第一=サム上|サムエル記下=サムエル記第二=サム下|列王記上=列王記第一=王上|\
        列王記下=列王記第二=王下|歴代誌上=歴代誌第一=代上|歴代誌下=歴代誌第二=代下|エズラ記=エズ|ネヘミヤ記=ネヘ|エステル記=エス|ヨブ記=ヨブ|詩篇=詩編=詩|箴言=箴|伝道者の書=伝道の書=コヘレトの言葉=伝|\
        雅歌=雅|イザヤ書=イザ|エレミヤ書=エレ|哀歌=哀|エゼキエル書=エゼ|ダニエル書=ダニ|ホセア書=ホセ|ヨエル書=ヨエ|アモス書=アモ|オバデヤ書=オバ|ヨナ書=ヨナ|ミカ書=ミカ|ナホム書=ナホ|ハバクク書=ハバ|\
        ゼパニヤ書=ゼファニヤ書=ゼパ|ハガイ書=ハガ|ゼカリヤ書=ゼカ|マラキ書=マラ|マタイの福音書=マタイによる福音書=マタイ=マタ|マルコの福音書=マルコによる福音書=マルコ=マコ|ルカの福音書=ルカによる福音書=ルカ|\
        ヨハネの福音書=ヨハネによる福音書=ヨハネ=ヨハ|使徒の働き=使徒言行録=使徒行伝=使徒=使|ローマ人への手紙=ローマの信徒への手紙=ローマ=ロマ|\
        コリント人への手紙第一=コリントの信徒への手紙一=第一コリント=1コリント=一コリ|コリント人への手紙第二=コリントの信徒への手紙二=第二コリント=2コリント=二コリ|ガラテヤ人への手紙=ガラテヤの信徒への手紙=ガラ|\
        エペソ人への手紙=エフェソの信徒への手紙=エペ=エフェ|ピリピ人への手紙=フィリピの信徒への手紙=ピリ=フィリ|コロサイ人への手紙=コロサイの信徒への手紙=コロ|\
        テサロニケ人への手紙第一=テサロニケの信徒への手紙一=第一テサロニケ=1テサロニケ=一テサ|テサロニケ人への手紙第二=テサロニケの信徒への手紙二=第二テサロニケ=2テサロニケ=二テサ|\
        テモテへの手紙第一=テモテへの手紙一=第一テモテ=1テモテ=一テモ|テモテへの手紙第二=テモテへの手紙二=第二テモテ=2テモテ=二テモ|テトスへの手紙=テト|ピレモンへの手紙=フィレモンへの手紙=ピレ=フィレ|\
        ヘブル人への手紙=ヘブライ人への手紙=ヘブ|ヤコブの手紙=ヤコ|ペテロの手紙第一=ペトロの手紙一=第一ペテロ=1ペテロ=1ペトロ=一ペテ|ペテロの手紙第二=ペトロの手紙二=第二ペテロ=2ペテロ=2ペトロ=二ペテ|\
        ヨハネの手紙第一=ヨハネの手紙一=第一ヨハネ=1ヨハネ=一ヨハ|ヨハネの手紙第二=ヨハネの手紙二=第二ヨハネ=2ヨハネ=二ヨハ|ヨハネの手紙第三=ヨハネの手紙三=第三ヨハネ=3ヨハネ=三ヨハ|ユダの手紙=ユダ|\
        ヨハネの黙示録=黙示録=黙"),
    ("vi", "\
        Sáng-thế Ký=Sáng thế=Sa=Sáng|Xuất Ê-díp-tô Ký=Xuất hành=Xu=Xuất|Lê-vi Ký=Lê=Lê-vi|Dân-số Ký=Dân số=Dân|\
        Phục-truyền Luật-lệ Ký=Phục truyền=Phục|Giô-suê=Giôs|Các Quan Xét=Quan xét=Quan|Ru-tơ=Ru|1 Sa-mu-ên=1 Sam|\
        2 Sa-mu-ên=2 Sam|1 Các Vua=1 Vua|2 Các Vua=2 Vua|1 Sử-ký=1 Sử|2 Sử-ký=2 Sử|E-xơ-ra|Nê-hê-mi=Nê|Ê-xơ-tê|Gióp|\
        Thi-thiên=Thi thiên=Thi|Châm-ngôn=Châm|Truyền-đạo=Truyền|Nhã-ca=Nhã|Ê-sai|Giê-rê-mi=Giê|Ca-thương=Ca|\
        Ê-xê-chi-ên=Ê-xê|Đa-ni-ên=Đa|Ô-sê|Giô-ên|A-mốt|Áp-đia|Giô-na|Mi-chê|Na-hum|Ha-ba-cúc|Sô-phô-ni|A-ghê|Xa-cha-ri|\
        Ma-la-chi|Ma-thi-ơ=Mat|Mác|Lu-ca=Lu|Giăng|Công-vụ các Sứ-đồ=Công vụ=Công|Rô-ma=Rô|1 Cô-rinh-tô=1 Cô|\
        2 Cô-rinh-tô=2 Cô|Ga-la-ti|Ê-phê-sô=Êph|Phi-líp|Cô-lô-se|1 Tê-sa-lô-ni-ca=1 Tê|2 Tê-sa-lô-ni-ca=2 Tê|\
        1 Ti-mô-thê=1 Tim|2 Ti-mô-thê=2 Tim|Tít|Phi-lê-môn|Hê-bơ-rơ=Hê|Gia-cơ=Gia|1 Phi-e-rơ=1 Phi|2 Phi-e-rơ=2 Phi|\
        1 Giăng|2 Giăng|3 Giăng|Giu-đe|Khải-huyền=Khải thị=Khải"),
    ("fil", "\
        Genesis|Exodo=Exodus|Levitico=Leviticus|Mga Bilang=Bilang|Deuteronomio=Deuteronomy|Josue=Joshua|Mga Hukom=Hukom|\
        Ruth|1 Samuel|2 Samuel|1 Mga Hari=1 Hari|2 Mga Hari=2 Hari|1 Mga Cronica=1 Cronica|2 Mga Cronica=2 Cronica|Ezra|\
        Nehemias|Ester|Job|Mga Awit=Awit|Mga Kawikaan=Kawikaan|Eclesiastes=Ang Mangangaral|\
        Awit ni Solomon=Awit ng mga Awit|Isaias|Jeremias|Mga Panaghoy=Panaghoy|Ezekiel|Daniel|Hosea=Oseas|Joel|Amos|\
        Obadias|Jonas|Mikas|Nahum|Habakuk|Zefanias=Sofonias|Hagai|Zacarias|Malakias|Mateo|Marcos|Lucas|Juan|\
        Mga Gawa=Gawa|Mga Taga-Roma=Roma|1 Mga Taga-Corinto=1 Corinto|2 Mga Taga-Corinto=2 Corinto|\
        Mga Taga-Galacia=Galacia|Mga Taga-Efeso=Efeso|Mga Taga-Filipos=Filipos|Mga Taga-Colosas=Colosas|\
        1 Mga Taga-Tesalonica=1 Tesalonica|2 Mga Taga-Tesalonica=2 Tesalonica|1 Timoteo|2 Timoteo|Tito|Filemon|\
        Mga Hebreo=Hebreo|Santiago|1 Pedro|2 Pedro|1 Juan|2 Juan|3 Juan|Judas|Pahayag=Apocalipsis"),
    ("ru", "\
        Бытие=Быт|Исход=Исх|Левит=Лев|Числа=Чис|Второзаконие=Втор|Иисус Навин=Нав=Книга Иисуса Навина|Судьи=Суд|Руфь|\
        1 Царств=1 Цар|2 Царств=2 Цар|3 Царств=3 Цар|4 Царств=4 Цар|1 Паралипоменон=1 Пар|2 Паралипоменон=2 Пар|\
        Ездра=Езд|Неемия=Неем|Есфирь=Есф|Иов|Псалтирь=Псалом=Пс=Псалтырь|Притчи=Притч=Прит|Екклесиаст=Еккл=Екк|\
        Песнь Песней=Песн=Песни Песней|Исаия=Ис|Иеремия=Иер|Плач Иеремии=Плач|Иезекииль=Иез|Даниил=Дан|Осия=Ос|\
        Иоиль=Иоил|Амос=Ам|Авдий=Авд|Иона|Михей=Мих|Наум|Аввакум=Авв|Софония=Соф|Аггей=Агг|Захария=Зах|Малахия=Мал|\
        Матфея=Мф=Матф=От Матфея|Марка=Мк=Мар=От Марка|Луки=Лк=Лук=От Луки|Иоанна=Ин=Иоан=От Иоанна|Деяния=Деян|\
        Римлянам=Рим|1 Коринфянам=1 Кор|2 Коринфянам=2 Кор|Галатам=Гал|Ефесянам=Еф|Филиппийцам=Флп=Фил|Колоссянам=Кол|\
        1 Фессалоникийцам=1 Фес|2 Фессалоникийцам=2 Фес|1 Тимофею=1 Тим|2 Тимофею=2 Тим|Титу=Тит|Филимону=Флм|\
        Евреям=Евр|Иакова=Иак|1 Петра=1 Пет|2 Петра=2 Пет|1 Иоанна=1 Ин|2 Иоанна=2 Ин|3 Иоанна=3 Ин|Иуды=Иуд|\
        Откровение=Откр=Отк"),
    ("sw", "\
        Mwanzo|Kutoka|Mambo ya Walawi=Walawi|Hesabu|Kumbukumbu la Torati=Kumbukumbu=Torati|Yoshua|Waamuzi|Ruthu|\
        1 Samweli|2 Samweli|1 Wafalme|2 Wafalme|1 Mambo ya Nyakati=1 Nyakati|2 Mambo ya Nyakati=2 Nyakati|Ezra|Nehemia|\
        Esta|Ayubu|Zaburi|Mithali|Mhubiri|Wimbo Ulio Bora=Wimbo wa Sulemani|Isaya|Yeremia|Maombolezo|Ezekieli|Danieli|\
        Hosea|Yoeli|Amosi|Obadia|Yona|Mika|Nahumu|Habakuki|Sefania|Hagai|Zekaria|Malaki|Mathayo|Marko|Luka|Yohana|\
        Matendo ya Mitume=Matendo|Warumi|1 Wakorintho|2 Wakorintho|Wagalatia|Waefeso|Wafilipi|Wakolosai|1 Wathesalonike|\
        2 Wathesalonike|1 Timotheo|2 Timotheo|Tito|Filemoni|Waebrania|Yakobo|1 Petro|2 Petro|1 Yohana|2 Yohana|3 Yohana|\
        Yuda|Ufunuo wa Yohana=Ufunuo"),
];
