import { View } from "react-native";
import Svg, { Circle, Defs, G, LinearGradient, Path, Rect, Stop } from "react-native-svg";
import { color } from "@/theme/tokens";

// One continuous horizon. Wide covers leave the left shore clear for text.
export function Landscape({ fade = false, tall = false }: { fade?: boolean; tall?: boolean }) {
  return (
    <View pointerEvents="none" aria-hidden accessible={false} style={{ position: "absolute", inset: 0 }}>
      <Svg
        width="100%"
        height="100%"
        viewBox={tall ? "138 -105 382 327" : "0 0 520 222"}
        preserveAspectRatio={fade ? "xMaxYMax meet" : "xMaxYMax slice"}
      >
        <Defs>
          <LinearGradient id="dawn" x1="0" y1="0" x2="0" y2="1">
            <Stop offset="0" stopColor={color.mist} />
            <Stop offset="0.65" stopColor="#fff2d7" />
          </LinearGradient>
          <LinearGradient id="shore" x1="0" y1="0" x2="1" y2="0">
            <Stop offset="0.04" stopColor={color.mist} />
            <Stop offset="0.2" stopColor={color.mist} stopOpacity="0.94" />
            <Stop offset="0.38" stopColor={color.mist} stopOpacity="0.5" />
            <Stop offset="0.56" stopColor={color.mist} stopOpacity="0" />
          </LinearGradient>
        </Defs>
        <Rect width={520} height={222} fill="url(#dawn)" />
        <Circle cx={335} cy={93} r={46} fill="#fff1c9" />
        <Circle cx={335} cy={93} r={36} fill="#f7bc64" />
        <Path
          fill="#fffaf0"
          d="M219 88h107c-19-1-22-8-34-6-7-11-26-11-36 0-14-3-18 5-37 6ZM411 44h90c-11-2-19-7-29-5-13-10-22-5-26 0-14-2-19 4-35 5Z"
        />
        <Path
          fill="#c5dad2"
          d="M0 114 36 124 75 117 93 120 129 132 168 125 206 109 252 120 290 110 321 125 360 112 399 123 448 104 502 117 520 108V222H0Z"
        />
        <Path fill="#91bcb1" d="M0 128Q64 123 138 151T291 140Q344 117 392 132T520 95V222H0Z" />
        <Path fill="#fff3ce" d="M64 154h348v68H64z" />
        <Path fill="#b2cdc0" d="M197 161h140l-43 3h-97zM266 173h74l-57 4h-58zM119 182h134l-58 5h-76z" />
        <Path
          fill="#558e83"
          d="M520 110C475 113 467 146 401 140S316 151 279 157L520 163ZM0 138c73-8 75 29 174 25l60 7H0Z"
        />
        <Path fill="#376e64" d="M340 173c45-25 112-9 180-42v91H209Z" />
        <Path fill="#699378" d="M0 146c72 0 88 34 169 35s153 25 163 41H0Z" />
        <Path fill="#244f47" d="M0 170c89-3 140 26 190 29s77 7 115 23H0Z" />
        <G fill="#24584f">
          <Path d="M464 156q-11-31 1-70 14 47 4 71zm14-8q-7-31 3-56 9 28 3 55zm-132 20q-8-18 1-43 9 29 3 42z" />
          <Path d="M354 164q-6-28 4-55 9 34 1 56zM52 186q-12-34-1-64 16 39 8 66zm18-1q-6-22 1-43 10 23 4 45z" />
        </G>
        <Path fill="#f4d59e" d="m391 122 48-9 20 16v35h-68z" />
        <Path fill="#fff9e8" d="m370 132 19-19 21 20v33h-40z" />
        <Path fill="#b65e3d" d="m389 110 52-1 23 23h-53z" />
        <Path fill="#803d2e" d="m365 134 24-24 24 24h-5l-19-18-19 18Z" />
        <Path fill="#fff6de" d="M378 91h21v44h-21z" />
        <Path fill="#e6b57b" d="m399 91 8 3v33l-8-7z" />
        <Path fill="#23524d" d="m375 94 13-34 15 34zm8 71v-19a6 6 0 0 1 12 0v19zm2-53v-9a4 4 0 0 1 8 0v9z" />
        <Path stroke="#23524d" strokeWidth={2.6} strokeLinecap="round" d="M388 50v16m-6-10h12" />
        {[419, 432, 445].map((x) => (
          <Path key={x} fill="#6d6047" d={`M${x} 154v-10a3 3 0 0 1 6 0v10z`} />
        ))}
        <Path fill="#acc479" d="M520 139Q481 154 421 158T291 189L180 222h340Z" />
        <Path fill="#fff0bb" d="M387 160q-22 9-17 14c24 14 1 26-62 48h57c88-51-20-36 27-62z" />
        <Path
          fill="#498465"
          d="M520 151q-60 11-117 38t-94 33h211zM0 213q141 13 244-22 49-17 98-12l-112 43H0Z"
        />
        <Path
          fill="#194d46"
          d="M520 165c-68-2-71 46-156 42l-82 15h238zM0 189c12-11 32-10 40 1 14-6 34-1 36 9 27-5 45 4 56 16l97 7H0Z"
        />
        <Path
          transform={tall || fade ? undefined : "translate(22 -11)"}
          d="M264 54q6-3 11 2 2-6 9-7m-43 15q5-2 8 2 1-5 7-6m50-28q5-2 8 2 2-5 7-6"
          stroke="#345d58"
          fill="none"
          strokeWidth={2.3}
          strokeLinecap="round"
        />
        {fade && <Rect x={-4} width={524} height={222} fill="url(#shore)" />}
      </Svg>
    </View>
  );
}
