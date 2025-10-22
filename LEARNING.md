# Learning Journey: Building a Concurrent HTTP Server in Elixir

This document captures the learning process of building an HTTP server from scratch to understand Elixir, TCP networking, and concurrency.

## Table of Contents

1. [What We Built](#what-we-built)
2. [Core Concepts Learned](#core-concepts-learned)
3. [The Code Explained](#the-code-explained)
4. [How to Run and Test](#how-to-run-and-test)
5. [Visualizing Concurrency](#visualizing-concurrency)
6. [Next Steps](#next-steps)

---

## What We Built

A **concurrent HTTP server** that:
- Listens on a TCP port (default: 4000)
- Accepts multiple client connections simultaneously
- Spawns an isolated Elixir process for each connection
- Handles requests concurrently using Elixir's lightweight processes
- Demonstrates the power of the BEAM VM's concurrency model

**Current Features:**
- ✅ TCP socket listening
- ✅ Concurrent request handling (one process per connection)
- ✅ Basic HTTP response
- ✅ Process isolation (one crash doesn't affect others)

**Missing (To Be Added):**
- ❌ Error handling
- ❌ Supervision (fault tolerance)
- ❌ HTTP request parsing
- ❌ Routing
- ❌ Timeouts and resource limits

---

## Core Concepts Learned

### 1. TCP (Transmission Control Protocol)

**What is TCP?**
TCP is a reliable, connection-oriented protocol that guarantees data arrives in order and without errors.

**Key Characteristics:**
- **Connection-oriented**: Must establish a connection before data flows (three-way handshake)
- **Reliable**: Guarantees delivery and order
- **Bidirectional**: Both client and server can send/receive
- **Stream-based**: Data flows as a continuous stream of bytes

**TCP Lifecycle:**
```
1. LISTEN   → Server binds to a port and waits
2. ACCEPT   → Server accepts a client connection
3. RECEIVE  → Server reads data from the socket
4. SEND     → Server writes data back
5. CLOSE    → Connection is terminated
```

**Key Terms:**
- **Port**: A number (0-65535) identifying a specific service (e.g., 80 for HTTP, 4000 for our server)
- **Socket**: An endpoint for communication (like a phone line)
- **Listening Socket**: The main socket that waits for new connections
- **Client Socket**: A dedicated socket for each connected client

### 2. The Client-Server Model

```
┌─────────┐                    ┌─────────┐
│ Client  │                    │ Server  │
│ (Browser│  "GET /page"       │ (Waits  │
│ or curl)│───────────────────>│ for     │
│         │                    │ clients)│
│         │  "HTTP/1.1 200 OK" │         │
│         │<───────────────────│         │
└─────────┘                    └─────────┘
```

- **Server**: A program that waits for and responds to requests
- **Client**: A program that initiates requests (browser, curl, etc.)

### 3. Elixir Processes & Concurrency

**Elixir Processes are NOT OS threads!**

| Feature | OS Thread (Java/Python) | Elixir Process |
|---------|------------------------|----------------|
| Memory  | 1-8 MB each            | ~2 KB each     |
| Creation | Slow (~1ms)            | Fast (~1-3 μs) |
| Max count | Hundreds/thousands   | Millions       |
| Isolation | Shared memory          | Isolated memory |
| Communication | Shared state       | Message passing |

**Why Elixir is Perfect for Servers:**
- Lightweight processes enable handling thousands of concurrent connections
- Process isolation means one crash doesn't affect others
- BEAM VM automatically distributes processes across CPU cores
- Built-in fault tolerance through supervision

**Concurrency Pattern:**
```elixir
# Main process: Only accepts connections
accept_loop(socket) do
  client = accept(socket)
  spawn(handle_client(client))  # New process for each client
  accept_loop(socket)            # Immediately ready for next client
end

# Each client handled in isolation
handle_client(socket) do
  # This runs in its own process
  # Can crash without affecting others
end
```

### 4. Recursion & Tail Call Optimization (TCO)

**Recursion = Looping in Elixir**

Elixir doesn't have `while` or `for` loops. Instead, functions call themselves.

**Regular Recursion (Stack grows - BAD for infinite loops):**
```elixir
def countdown(0), do: "Done!"
def countdown(n) do
  result = countdown(n - 1)   # Recursive call
  IO.puts(n)                  # Work AFTER the call
  result                      # Need to remember n
end
# Stack grows: need to remember each n value
```

**Tail Recursion (Stack reused - GOOD for infinite loops):**
```elixir
def countdown(0), do: IO.puts("Done!")
def countdown(n) do
  IO.puts(n)                  # Work BEFORE
  countdown(n - 1)            # Recursive call (LAST thing!)
end
# Stack stays constant: nothing to remember after the call
```

**The Rule:** If the recursive call is the **last operation**, Elixir reuses the stack frame (Tail Call Optimization).

**Why This Matters for Our Server:**
```elixir
accept_loop(socket) do
  # ... accept and spawn ...
  accept_loop(socket)  # LAST thing - tail recursive!
end
# Can run FOREVER without stack overflow!
```

### 5. HTTP Over TCP

HTTP is just **formatted text** sent over TCP:

**Request:**
```http
GET /wildthings HTTP/1.1\r\n
Host: example.com\r\n
User-Agent: curl/8.7.1\r\n
Accept: */*\r\n
\r\n
```

**Response:**
```http
HTTP/1.1 200 OK\r\n
Content-Type: text/plain\r\n
Content-Length: 13\r\n
\r\n
Hello, World!
```

- `\r\n` = CRLF (Carriage Return + Line Feed) - HTTP's line ending
- Blank line separates headers from body
- Everything is just bytes over TCP

---

## The Code Explained

### Entry Point: `start/1`

```elixir
def start(port \\ 4000) do
  # Create a listening socket
  {:ok, listening_socket} = :gen_tcp.listen(port, [
    :binary,              # Receive data as binary
    packet: :raw,         # Don't parse packets, give raw TCP
    active: false,        # Blocking mode (we control when to read)
    reuseaddr: true       # Allow reusing port immediately
  ])

  IO.puts("🚀 Server listening on port #{port}...")

  # Enter the accept loop
  accept_loop(listening_socket)
end
```

**What happens:**
1. Creates a listening socket bound to the port
2. Enters the infinite accept loop

### The Accept Loop: `accept_loop/1`

```elixir
defp accept_loop(listening_socket) do
  # BLOCKS here until a client connects
  {:ok, client_socket} = :gen_tcp.accept(listening_socket)

  # Spawn a NEW process to handle this client
  pid = spawn(fn -> handle_client(client_socket) end)

  IO.puts("✅ Client connected! Spawned process #{inspect(pid)}")

  # IMMEDIATELY loop back to accept next client (don't wait!)
  accept_loop(listening_socket)
end
```

**Key insights:**
- **Blocks** at `accept` until someone connects
- **Spawns** a new process for each client
- **Immediately recurses** - doesn't wait for the spawned process
- This is how we achieve concurrency!

**Timeline:**
```
Time →
Client 1 connects → Spawn Process A → accept_loop recursion
                    Process A runs    ↓
                                      Client 2 connects → Spawn Process B
                                      Both A & B run concurrently!
```

### The Client Handler: `handle_client/1`

```elixir
defp handle_client(client_socket) do
  pid = self()  # Get current process ID

  IO.puts("📨 Process #{inspect(pid)} receiving request...")

  # Read request from client
  {:ok, request} = :gen_tcp.recv(client_socket, 0)

  IO.puts("📝 Process #{inspect(pid)} received request")

  # Build HTTP response
  response = """
  HTTP/1.1 200 OK\r
  Content-Type: text/plain\r
  Content-Length: 52\r
  \r
  Hello from process #{inspect(pid)}!
  Concurrent Elixir!
  """

  # Send response
  :gen_tcp.send(client_socket, response)

  # Close connection
  :gen_tcp.close(client_socket)

  IO.puts("👋 Process #{inspect(pid)} finished\n")

  # Process exits naturally here
end
```

**Key insights:**
- Runs in **its own process** (isolated from others)
- `self()` returns the current process ID (PID)
- If this crashes, other processes are unaffected
- Process exits when function ends (automatic cleanup)

---

## How to Run and Test

### Starting the Server

**Option 1: Direct execution**
```bash
mix run -e "Frigo.start(4000)"
```

**Option 2: IEx (Interactive Elixir)**
```bash
iex -S mix
iex(1)> Frigo.start(4000)
```

**Option 3: IEx with Observer (Visual debugging)**
```bash
# Plain iex (Observer works here)
iex
iex(1)> c "lib/frigo.ex"
iex(2)> :observer.start()  # Opens GUI
iex(3)> spawn(fn -> Frigo.start(4000) end)
```

### Testing with curl

**Single request:**
```bash
curl http://localhost:4000/test
```

**Concurrent requests (proves concurrency):**
```bash
curl http://localhost:4000/test1 & \
curl http://localhost:4000/test2 & \
curl http://localhost:4000/test3 & \
wait
```

**With verbose output:**
```bash
curl -v http://localhost:4000/test
```

**Manual TCP (using nc/netcat):**
```bash
nc localhost 4000
# Then type:
GET /test HTTP/1.1
Host: localhost

# Press Enter twice
```

### Expected Output

**Server logs:**
```
🚀 Server listening on port 4000...
✅ Client connected! Spawned process #PID<0.136.0> to handle it
📨 Process #PID<0.136.0> receiving request...
📝 Process #PID<0.136.0> received request
📤 Process #PID<0.136.0> sent response!
👋 Process #PID<0.136.0> finished and closed connection
```

**Client receives:**
```
Hello from process #PID<0.136.0>!
Concurrent Elixir!
```

---

## Visualizing Concurrency

### Using Observer (Elixir's Visual Debugger)

Observer lets you **see processes spawn in real-time**:

1. Start Observer: `:observer.start()`
2. Start server: `spawn(fn -> Frigo.start(4000) end)`
3. Send requests from another terminal
4. Watch in Observer:
   - **Applications tab**: Process trees
   - **Processes tab**: All running processes (see handle_client processes appear/disappear)
   - **Load Charts tab**: CPU/Memory spikes when requests arrive

**What the spikes mean:**
- Process count increases → New processes spawning
- Memory allocates → Each process gets its memory
- Then both drop → Processes exit, memory freed

### Process List in IEx

```elixir
# Count all processes
iex> length(Process.list())
45

# Send requests, then check again
iex> length(Process.list())
48  # Increased during request handling
```

---

## Next Steps

### Phase 1: Error Handling & Supervision (Current Goal)
- Add error handling for network failures
- Implement OTP Supervisor for fault tolerance
- Make server production-ready

### Phase 2: HTTP Parsing & Routing
- Parse HTTP request (method, path, headers, body)
- Add routing (different responses for different paths)
- Handle query parameters

### Phase 3: Advanced Features
- Request timeouts
- Connection limits
- Structured logging
- Metrics and monitoring
- Graceful shutdown

---

## Key Learnings Summary

1. **TCP is the foundation** - HTTP is just text over TCP
2. **Elixir processes are lightweight** - Can spawn millions
3. **Concurrency through isolation** - Each connection = separate process
4. **Recursion = looping** in functional programming
5. **Tail call optimization** enables infinite loops without stack overflow
6. **spawn creates isolation** - One crash doesn't affect others
7. **The accept loop never waits** - It spawns and immediately recurses

---

## Resources

- [Elixir TCP documentation](https://hexdocs.pm/elixir/gen-tcp.html)
- [Tail Call Optimization in Elixir](https://www.dino.codes/posts/tail-call-optimization-in-elixir)
- [Erlang's gen_tcp](https://www.erlang.org/doc/man/gen_tcp.html)
- [Elixir Processes](https://elixir-lang.org/getting-started/processes.html)

---

**Built with ❤️ while learning Elixir** 🚀
