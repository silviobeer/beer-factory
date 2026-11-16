// source: none (New candidate: OrderDialog, no such dialog in web-app)
// covers: title field and save button
// deviation: no validation, no further fields
export function OrderDialog() {
  return (
    <dialog open data-proto-id="web-order-dialog" data-proto-state="normal">
      <input data-proto-id="web-order-dialog.title" placeholder="Title" />
      <button data-proto-id="web-order-dialog.save">Save</button>
    </dialog>
  );
}
