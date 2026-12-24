# Show lyrics in OBS or vMix

myPresenter sends the Broadcast screen over NDI with a transparent background. OBS or vMix puts the lyrics over the camera picture.

## Before you start

- Connect the booth computer and the OBS or vMix computer to the same network. One computer can also do both tasks.
- To receive NDI in OBS, install the DistroAV plugin. vMix receives NDI without a plugin.

## Send the Broadcast screen

1. In **Edit**, open **Outputs**.
2. Select **Add output**.
3. In **Name**, type “Broadcast”.
4. In **Destination**, select **NDI**.
5. Open **Advanced settings**.
6. In **Alpha**, select **Straight**.
7. Select **Apply**.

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

## If the picture is not correct

- If the source is not in the list, check [the receiver status](14-previews.md) and the network.
- If the edges of the letters are dark, change **Alpha** to **Premultiplied**.
- If the sound plays two times, disable **Send audio over NDI** in **Settings**.
- To move the lyrics to the bottom of the picture, change the layout for Broadcast in [the display preset](04-looks-and-stage.md).
