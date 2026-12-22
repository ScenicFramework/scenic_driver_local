defmodule Scenic.Driver.Local.ToPortScriptsTest do
  # M-41: the C side (`c_src/scenic/script.c`, `put_script/1` and
  # `delete_script/1`) reads a script id's length as a native uint32, so
  # `del_script/2` must send it the way `put_script/3` does. Sent big-endian,
  # a 22-byte id was read as 369,098,752 bytes on x86: the script was never
  # deleted and each delete cost the driver ~0.25 s.
  use ExUnit.Case, async: true

  alias Scenic.Driver.Local.ToPort

  @cmd_put_script 0x01
  @cmd_del_script 0x02

  # A port onto `cat` hands back exactly the bytes the driver would write.
  defp sent_bytes(fun) do
    port = Port.open({:spawn_executable, System.find_executable("cat")}, [:binary])
    fun.(port)
    bytes = receive_bytes(port, <<>>)
    Port.close(port)
    bytes
  end

  defp receive_bytes(port, acc) do
    receive do
      {^port, {:data, data}} -> receive_bytes(port, acc <> data)
    after
      200 -> acc
    end
  end

  test "del_script sends the id's length in native byte order, as put_script does" do
    id = "hypercard-131-0f8fad5b-d9cb-469f-a165-70867728950e"

    assert sent_bytes(&ToPort.del_script(id, &1)) ==
             <<@cmd_del_script::unsigned-integer-size(32)-native,
               byte_size(id)::unsigned-integer-size(32)-native, id::binary>>

    <<@cmd_put_script::unsigned-integer-size(32)-native, put_len::binary-size(4), _::binary>> =
      sent_bytes(&ToPort.put_script("script", id, &1))

    <<@cmd_del_script::unsigned-integer-size(32)-native, del_len::binary-size(4), _::binary>> =
      sent_bytes(&ToPort.del_script(id, &1))

    assert del_len == put_len
  end
end
