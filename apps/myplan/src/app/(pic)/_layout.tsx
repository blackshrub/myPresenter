import { SessionGate } from "@/features/auth/session";
import { Workspace } from "@/features/booths/workspace";

export default function WorkLayout() {
  return (
    <SessionGate>
      <Workspace />
    </SessionGate>
  );
}
