// The gateway never allows evaluating code in the browser.
import { z } from "zod";

z.config({ jitless: true });

export { z };
