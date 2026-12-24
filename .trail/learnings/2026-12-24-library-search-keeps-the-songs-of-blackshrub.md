---
title: "Library search keeps the songs of every word ready, and a borrowed word index alone would miss lyrics"
author: Blackshrub
date: 2026-12-24
branch: road-import
id: l-2d053440
scope: repo
status: active
src: agent
touches:
  - api/src/search.rs
  - engine/src/store/sqlite.rs
---

## Decided
- A search looks through the words of the library, which are few, and not through the songs. Each word has its songs ready. Songs that are new or changed stand apart and are read one by one until there are 256 of them, so an edit never waits for new lists.
- The method comes from the owner's mail app Mailwoot. Its index was raced on the same 10,720 songs: it finds in 0.01 ms, but only words that begin like the query. It missed 22 % of our answers ("s'gala" for "segala", "setia-Mu" for "setiamu", a part inside a word). So we took the method and kept our own answers.
- 10,720 songs: 21 ms before, 0.17 ms now, 555 queries with identical answers. The library of our church: 1.4 ms before, 0.05 ms now.
- The full-text index in SQLite was written on every save and nothing read it. It is emptied once and no longer written.
- A database of our own would not help: the library is in memory, a slide change never reads the store, and most of a save is the disk itself.

## Tried and ruled out
- Bit marks for groups of three letters alone: 0.75 ms, because common words still leave thousands of songs to read.
- A text finder made again for each song: preparing it cost more than the search. It is made once for each query now.

## Watch out
- The empty full-text table stays in the file on purpose: an older version of the program expects it when somebody goes back.
- Songs have their number in the order of title and ID, so the first bits are the top of the page. Keep that order when you change how songs are arranged.
- When the store is read in parallel, keep the type of the error. As a string, a damaged store was not recognised and no backup was used.

In the code: api/src/search.rs (Words, Shelf), engine/src/store/sqlite.rs (parse_all).
