// Pending history requests. Kept free of QML so that Node can test it.
const LIMIT = 64

// Return the next queue, or null when the request had to be dropped. Deletions
// are explicit user requests, so they are accepted even when the queue is full.
function add(queue, request) {
  if (request.operation === "clear") return [request]
  if (request.operation !== "remove" && queue.length >= LIMIT) return null
  return queue.concat([request])
}
