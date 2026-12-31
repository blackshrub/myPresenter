# Show lyrics in OBS or vMix

myPresenter sends the Broadcast screen over NDI with a transparent background. OBS or vMix puts the lyrics over the camera picture.

## Before you start

- Connect the booth computer and the OBS or vMix computer to the same network. One computer can also do both tasks.
- To receive NDI in OBS, install the DistroAV plugin. vMix receives NDI without a plugin.

## Send the Broadcast screen

1. In **Edit**, open **Outputs**.
2. If **Broadcast** is in the list, select it.
3. If **Broadcast** is missing, select **Add output**.
4. For a new output, type “Broadcast” in **Name**.
5. In **Destination**, select “NDI”.
6. Open **Advanced settings**.
7. In **Alpha**, select **Straight**.
8. Select **Apply**.

The NDI source name shows below **Destination**. myPresenter uses the name “Broadcast” to find the screen for the stream.

## Receive the lyrics in OBS

1. In OBS, add an “NDI Source”.
2. Select the source with “Broadcast” in its name.
3. Put this source above the camera source.
4. In myPresenter, send a lyric slide.
5. Check the lyrics over the camera picture.

## Receive the lyrics in vMix

1. In vMix, select “Add Input”.
2. Open “NDI / Desktop Capture”.
3. Select the source with “Broadcast” in its name.
4. Put this input on an overlay channel.
5. In myPresenter, send a lyric slide.
6. Check the lyrics over the camera picture.

## Send the lyrics to a video switcher over HDMI

A switcher such as an ATEM Mini has no NDI. Connect an HDMI output of the booth computer to an input of the switcher.

1. In **Edit**, open **Outputs**.
2. Select **Add output**.
3. In **Destination**, select the monitor that is the switcher.
4. Open **Advanced settings**.
5. In **For a video switcher**, select **Lyrics on green**.
6. Select **Apply**.
7. On the switcher, set a chroma key for this input.

If your switcher has a luma key only, select **Lyrics on black**. Backgrounds do not show on this output.

## Send the lyrics to a video switcher over SDI

You can use an SDI card from Blackmagic, such as a DeckLink or an UltraStudio. A card with two SDI connectors can send key and fill: the lyrics on one connector and their key on the other.

1. Install the “Desktop Video” program from Blackmagic.
2. Connect the card to the switcher.
3. In **Edit**, open **Outputs**.
4. Select **Add output**.
5. In **Destination**, select the SDI card.
6. In **For a video switcher**, select **Key and fill**.
7. Select **Apply**.
8. On the switcher, select the two inputs as fill and key.
9. On an ATEM, enable “Pre Multiplied Key”.

The signal of the card shows below **Destination**. The frame rate must agree with the switcher. To change it, use **Frame rate for all outputs**.

If the card has one connector, select **Lyrics on green** or **Lyrics on black**. The SDI output has no sound.

## If the picture is not correct

- If the source is not in the list, check [the receiver status](14-previews.md) and the network.
- If the edges of the letters are dark, change **Alpha** to **Premultiplied**.
- If the sound plays two times, disable **Send audio over NDI** in **Settings**.
- To move the lyrics to the bottom of the picture, change the layout for Broadcast in [the display preset](04-looks-and-stage.md).
