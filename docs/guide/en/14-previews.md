# Screens in the On air pane

In **Live**, the **On air** pane shows Audience, Broadcast and Stage. A name that you typed in the output settings stays the same.

- To check an NDI receiver, select the picture of a screen that shows receiver status.
- To [hide the picture on one screen](04-looks-and-stage.md), select the eye next to the screen name.
- To close **Readiness**, press Esc.

## Monitor Broadcast while you edit

1. In **Live**, right-click the Broadcast picture.
2. Select “Open Broadcast in a window”.
3. Switch to **Edit**.

The same action is available in the search results for Broadcast (Ctrl+K).

To enlarge the picture, select **Full screen**. On Windows, **Keep on top** keeps the picture above other windows.

If the connection stops, check the time of the last picture. Closing the window leaves the output on.

## NDI receiver status

Move the pointer over the picture to see the receiver status. If there was an audio interruption, the message also shows its duration.

- **vMix PGM** means that the receiver has this output on air.
- **vMix PVW** means that the receiver shows this output in preview.
- “1 receiver” means that one application reads this output without a program or preview report.
- **Not connected to a screen** means that no application or TV reads this output. Check the vMix computer or the TV that uses this output. You can ignore this for a spare screen.

PGM and PVW are mixer labels. NDI reports the receiver status. This status does not identify the receiver application.

## If the picture stutters

myPresenter checks each screen that has a receiver. A warning appears if myPresenter misses more than 1% of the frames in 20 seconds. This includes delays when myPresenter prepares or sends a frame.

1. Select the screen image in **On air**.
2. Check the screen name and the percentage in **Readiness**.
3. Check the picture at the receiver.
4. Close apps that the service does not use.
5. Check again after 20 seconds.

## Example at the church

- **Audience** sends the Audience picture to vMix for the LED wall.
- **Broadcast** sends text for the lower part of the YouTube picture.
- **Stage** shows the material for the people on stage.
