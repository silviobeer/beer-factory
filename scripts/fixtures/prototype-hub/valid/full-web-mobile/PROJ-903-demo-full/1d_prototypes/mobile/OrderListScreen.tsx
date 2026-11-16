// source: app-worker/src/components/buttons/FloatingButton.tsx@c6c6d7f
// covers: floating add button and the order list rows
// deviation: no scrolling behaviour, no pull to refresh
import { orders } from "../shared/orders.fixture";

export function OrderListScreen() {
  return (
    <section data-proto-id="mobile-order-list" data-proto-state="normal">
      {orders.map((o) => (
        <article key={o.id} data-proto-id={`mobile-order-list.row-${o.id}`}>{o.title}</article>
      ))}
    </section>
  );
}
