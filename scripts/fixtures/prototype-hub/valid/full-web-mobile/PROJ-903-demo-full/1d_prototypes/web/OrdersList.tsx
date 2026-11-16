// source: web-app/src/components/OrdersTable.tsx@3f2a9c1
// covers: orders table with rows and the new-order button
// deviation: no filters, no pagination
// reference: 0_context/references/web-orders-list.png
import { orders } from "../shared/orders.fixture";

export function OrdersList() {
  return (
    <main data-proto-id="web-orders-list" data-proto-state="normal">
      <h1>Orders</h1>
      <ul>
        {orders.map((o) => (
          <li key={o.id} data-proto-id={`web-orders-list.row-${o.id}`}>{o.title}</li>
        ))}
      </ul>
      <button data-proto-id="web-orders-list.new-order">New order</button>
    </main>
  );
}
