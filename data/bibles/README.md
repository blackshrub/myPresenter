# Bibles in this folder

| File | Text | Rights |
| --- | --- | --- |
| `KJV.json` | King James Version | Public domain in most countries. In the United Kingdom the Crown holds the printing rights |
| `CUVS.json` | Chinese Union Version of 1919 (和合本) in simplified characters | Public domain |

We compared both with the public-domain texts of [eBible.org](https://ebible.org/find/) on 23 December 2026. The KJV
has the same letters in 30,992 of 31,102 verses; most of the rest differ in headings such as the Hebrew letters of
Psalm 119. On 25 December 2026 we removed the marks of the source file from the KJV: the brackets around words added by
the translators, the marks around the words of Jesus, and the Hebrew letters of Psalm 119. In the CUVS we removed stray
braces and gave John 7:53 and 3 John 15 their own verse again. Our CUVS keeps the names and characters of 1919 (约但河, 伯拉河, 玛代), where eBible's edition has modern ones.

myPresenter reads every `*.json` file in this folder. To use another translation, get the publisher's
permission, write the file in the same form and keep it on your own computers. Do not send it to this
repository.

```json
{"abbreviation": "XYZ", "name": "Name of the translation", "language": "en", "copyright": "...",
 "books": [{"number": 1, "name": "Genesis", "chapters": [["verse 1", "verse 2"]]}]}
```

A verse whose text stands with an earlier one, as in translations that print "6-7", holds only that verse in brackets:
`"(1:6)"`. myPresenter then shows the joined text under both numbers.

`language` is `id`, `en` or `zh`. A Bible holds 66 books in the usual Protestant order.
