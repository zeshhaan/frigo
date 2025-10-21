defmodule Frigo do
  @moduledoc """
  A simple HTTP server built from scratch using TCP sockets.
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

    # Step 2: Accept a client connection (this blocks until a client connects)
    {:ok, client_socket} = :gen_tcp.accept(listening_socket)
    IO.puts("✅ Client connected!")

    # Step 3: Receive data from the client
    # The second argument 0 means "read whatever is available"
    {:ok, request} = :gen_tcp.recv(client_socket, 0)
    IO.puts("📨 Received request:")
    IO.puts(request)

    # Step 4: Send a simple HTTP response
    response = """
    HTTP/1.1 200 OK\r
    Content-Type: text/plain\r
    Content-Length: 13\r
    \r
    Hello, World!
    """

    :gen_tcp.send(client_socket, response)
    IO.puts("📤 Sent response!")

    # Step 5: Close the connection
    :gen_tcp.close(client_socket)
    IO.puts("👋 Connection closed")
  end
end
