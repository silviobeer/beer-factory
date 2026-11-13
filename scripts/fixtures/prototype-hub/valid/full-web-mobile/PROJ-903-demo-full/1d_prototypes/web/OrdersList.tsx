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
