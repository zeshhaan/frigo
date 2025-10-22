defmodule Frigo do
  @moduledoc """
  A concurrent HTTP server built from scratch using TCP sockets and Elixir processes.

  This server demonstrates Elixir's concurrency model by spawning a new process
  for each incoming connection, allowing multiple clients to be handled simultaneously.
  """

  @doc """
  Starts the HTTP server on the specified port.

  ## Examples

      iex> Frigo.start(4000)
  """
  def start(port \\ 4000) do
    # Step 1: Create a listening socket
    # Options explained:
    # - :binary - receive data as binary (bytes)
    # - packet: :raw - don't do any packet processing, give us raw TCP
    # - active: false - blocking mode (we control when to receive)
    # - reuseaddr: true - allow reusing the port immediately after closing
    {:ok, listening_socket} = :gen_tcp.listen(port, [
      :binary,
      packet: :raw,
      active: false,
      reuseaddr: true
    ])

    IO.puts("🚀 Server listening on port #{port}...")
    IO.puts("📊 Run :observer.start() in IEx to watch processes spawn!\n")

    # Step 2: Enter the accept loop
    # This will continuously accept new connections
    accept_loop(listening_socket)
  end

  @doc """
  Continuously accepts new client connections and spawns a process for each.

  This is a recursive function that:
  1. Accepts a client connection (blocks until a client connects)
  2. Spawns a NEW process to handle that client
  3. Immediately loops back to accept the NEXT client (doesn't wait!)

  This pattern allows handling multiple clients concurrently.
  """
  defp accept_loop(listening_socket) do
    # Accept a client connection (this blocks until someone connects)
    {:ok, client_socket} = :gen_tcp.accept(listening_socket)

    # Spawn a NEW process to handle this client
    # spawn/1 returns the PID (Process ID) of the new process
    pid = spawn(fn -> handle_client(client_socket) end)

    IO.puts("✅ Client connected! Spawned process #{inspect(pid)} to handle it")

    # IMPORTANT: We immediately loop back to accept the next client
    # We do NOT wait for the spawned process to finish!
    # This is how we achieve concurrency - the accept loop is always ready
    accept_loop(listening_socket)
  end

  @doc """
  Handles a single client connection in its own isolated process.

  Each client gets its own process, so:
  - Multiple clients can be processed simultaneously
  - If one crashes, others are unaffected
  - Each has its own memory and state
  """
  defp handle_client(client_socket) do
    # Get the current process ID for logging
    pid = self()

    IO.puts("📨 Process #{inspect(pid)} receiving request...")

    # Step 1: Receive data from the client
    # The second argument 0 means "read whatever is available"
    {:ok, request} = :gen_tcp.recv(client_socket, 0)

    IO.puts("📝 Process #{inspect(pid)} received:\n#{String.slice(request, 0, 100)}...")

    # Step 2: Send a simple HTTP response
    response_body = "Hello from process #{inspect(pid)}!\nConcurrent Elixir!\n"

    response = """
    HTTP/1.1 200 OK\r
    Content-Type: text/plain\r
    Content-Length: #{byte_size(response_body)}\r
    \r
    #{response_body}"""

    :gen_tcp.send(client_socket, response)
    IO.puts("📤 Process #{inspect(pid)} sent response!")

    # Step 3: Close the connection
    :gen_tcp.close(client_socket)
    IO.puts("👋 Process #{inspect(pid)} finished and closed connection\n")

    # The process exits here naturally after handling the request
  end
end
