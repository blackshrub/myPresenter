# Change slides with MIDI or OSC

A MIDI pedal, pad or keyboard can change the slides. Other programs and tablets can do this with OSC messages.

## Connect a MIDI device

1. Connect the device to the booth computer.
2. Open **Settings**.
3. Select **More connections**.
4. Select **MIDI and OSC**.
5. Select your device in **MIDI device**.
6. Press a key on the device.
7. Select what the key does.
8. For each other key, do steps 6 and 7 again.
9. Close **Settings**.

While the page **MIDI and OSC** is open, the keys of the device and OSC messages do not change the screens.

If the device loses its connection, its keys work again when you connect it.

## What a key can do

- **Next slide** and **Previous slide** follow the rundown.
- **Next card** and **Previous card** go to another card in the rundown.
- “Next Verse”, “Next Chorus” and the other parts go to that part of the song on the screens. After the last chorus, “Next Chorus” goes to the first one.
- **One key for each slide, from slide 1** uses this key and the 31 keys after it. For example, if you select it for note 36, note 38 shows slide 3.
- **Clear slide** and **Clear all** clear the screens.

If a musician plays the device during the service, its notes and its sustain pedal also change the slides. A separate pedal or pad is safer.

A slide that you cue with a right-click is for the **Next** button only. A MIDI key or an OSC message does not use it.

## Receive OSC messages

1. Open **Settings**.
2. Select **More connections**.
3. Select **MIDI and OSC**.
4. Enable **Receive OSC messages**.
5. In the other program, type the address and the port from this page.
6. Send a message from the other program.

The page shows the last message that it received.

Every device on this network can then change the slides. OSC is only for a network that you trust.

Windows can ask one time if myPresenter can use the network. Select “Allow”.

## OSC messages

- `/mypresenter/next` shows the next slide.
- `/mypresenter/previous` shows the previous slide.
- `/mypresenter/next-card` goes to the next card.
- `/mypresenter/previous-card` goes to the previous card.
- `/mypresenter/slide/3` shows slide 3 of the song on the screens.
- `/mypresenter/section/Chorus` goes to the next chorus of this song.
- `/mypresenter/clear-text` clears the slide.
- `/mypresenter/clear-all` clears everything.

A button that sends 1 when you press it and 0 when you release it changes the slide one time.
