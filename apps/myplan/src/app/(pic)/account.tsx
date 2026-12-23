import { Account } from "@/features/auth/account";
import { TabContent } from "@/platform/tabs";
export default function AccountRoute() {
  return (
    <TabContent>
      <Account />
    </TabContent>
  );
}
