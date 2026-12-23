# Check the rundown before the service

**Readiness** checks the rundown on this computer. The check does not change the live screens.

In **Live**, the check uses the rundown on air. In **Edit**, it uses the open rundown. The name of the rundown is above the results.

## Run the check

1. Open the rundown in **Edit**.
2. Select **Readiness** in the title bar.

**Edit** checks for missing files and library items before the service. Select the issue icon on a card to see the issue and the available fixes in **Readiness**.

**Edit** checks the slides when the screens are idle. It shows the result after the check. You can also select **Check content** to start the slide check.

During a service, the check of files and library items still runs by itself after the rundown changes. Check the slide layouts after the service.

## Check the booth computer

1. Select **Readiness** at the top right.
2. If a screen shows **Not connected to a screen**, start vMix.
3. If that screen uses a TV, select the source on the TV.
4. Check the warnings in **System health**.
5. Open **Technical details** for the computer, NDI and streaming values.

You can leave a spare screen without a receiver. The check time uses the clock at the booth.

The saved OBS profile shows settings from a file. Streaming suggestions from this profile have no effect on the system score.

**Frame rate** shows the available settings. 60 FPS and 59.94 FPS are different rates. A **saved** value comes from the OBS or vMix settings file. Check that value in the application you use.

**OBS rendering** shows how many frames OBS could not render in time. This value needs at least 20 seconds of data from obs-websocket. The check also works when streaming is off.

1. Check the picture in OBS.
2. If you plan to stream, open the OBS streaming suggestions in **Readiness**.

If a monitor is disconnected, myPresenter keeps its output assignment.

1. Make sure the projector or monitor is on.
2. Check the cable and input.
3. Wait for Windows to detect the display.
4. Check the picture on the screen.

**Frame time** shows the processing time for 99% of the frames in the last 10 seconds. It excludes the delay at the physical screen. If the time exceeds the target, check the picture on that screen.

If a frame exceeds the target, also check the time for the slowest frame. This time includes the time to read the picture from the GPU.

**Active video** shows how many videos use the GPU and CPU. CPU playback can also be smooth. **Local audio** shows the device connection. Before the service, check the sound at the speakers.

## Read the result

Each line says what is wrong and what the service shows if you do nothing. For example:

- a line that is too long for the lower third of the live stream;
- text outside the safe area of a screen;
- text under an LED mask;
- text that is hard to read over its background;
- a video, a picture or a font that is not on this computer;
- a spelling suggestion or a word for God that does not follow the church's rules;
- a verse that is not the same as the Bible text;
- a presentation missing from the library or without slides. Next skips this card.

myPresenter does not check the words in a speaker's file, such as a PDF, PowerPoint or Canva file.

The title bar shows **Ready** or the number of things to check. Select it to open **Readiness**. The panel shows a **Content** score and a **System** score from 0 to 100. Green cards have no findings. Yellow cards need a review. Red cards need a fix.

A content score of 100 means the check found no issues in the cards. The system score only applies to the booth computer.

One missing file on several cards shows as one finding. One repair applies to all those cards, except the card on air.

## Replace a missing file

On the booth computer, find the original file.

1. Select **Find file…** on the finding.
2. Select the file.

On the Web, use a file from the booth library.

1. Select **Replace file** on the finding.
2. Select a picture or video.
3. Select **Replace file** for the card or **Use as background** for the background.
4. To trim a video, open **Edit playback**.
5. Check the result in **Readiness**.

During a service, the Web app checks only files and the library. Check the slides after the service.

## Go to a slide with a problem

1. Select the line.

The slide shows in **Edit**. To fix its text, open the song in **Edit**.

When the **Plays** switch of a slide is off, the slide does not show in the service.

If the rundown changes after the check, select **Check again**.

## Make text easier to read

1. In **Readiness**, select the warning about text that is hard to read on the selected screen.
2. In the card editor, select the text element that you want to change.
3. Select a color in the **Color** row.
4. Check the result on the selected screen in the editor.
5. Select **Save to card**.

For a video background, the time below the preview identifies the frame from the check. If there is no time, the preview shows the start of the video. Changes to this card do not change the preset.
