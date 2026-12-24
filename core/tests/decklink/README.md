# A simulated DeckLink driver

`driver.cpp` stands in for Blackmagic's driver in the tests of the SDI output (`core/tests/sdi.rs`). It is made
from Blackmagic's own headers, version 12.0, so a call in a wrong place fails a test. The headers keep their licence,
which is at the top of each file. Nothing here goes into the app.

To try the app with it on Linux: `core/tests/decklink/build.sh /tmp/driver.so`, then start the core with
`MYPRESENTER_DECKLINK=/tmp/driver.so`.
