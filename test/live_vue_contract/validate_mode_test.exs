# put_validate/1 is per process: two async modules push the same invalid payload in parallel,
# one with :warn (from a Task, which sees the test process in $callers), one with the default.
defmodule LiveVueContract.ValidateModeCase do
  @moduledoc false
  alias LiveVueContract.Events

  @object fn props, required ->
    %{"type" => "object", "properties" => props, "required" => required}
  end

  @contract %{
    "Board" => @object.(%{}, []),
    "$events" => %{
      "save" => [
        %{
          "payload" => @object.(%{"id" => %{"type" => "number"}}, ["id"]),
          "reply" => nil,
          "components" => ["Board"],
          "declared" => ["assets/vue/Board.vue"]
        }
      ]
    }
  }

  @rounds 200

  def rounds, do: @rounds

  # Both modules point :contract at the same file: one path whatever the order they start in.
  def contract! do
    json = JSON.encode!(@contract)
    hash = :crypto.hash(:sha256, json) |> Base.encode16(case: :lower) |> binary_part(0, 12)
    path = Path.join(System.tmp_dir!(), "lvc_validate_mode_#{hash}.json")

    unless File.read(path) == {:ok, json} do
      tmp = "#{path}.#{System.unique_integer([:positive])}"
      File.write!(tmp, json)
      File.rename!(tmp, path)
    end

    Application.put_env(:live_vue_contract, :contract, path)
  end

  def live_view do
    mod = :"Elixir.LiveVueContract.ValidateModeTest.L#{System.unique_integer([:positive])}"

    Code.compile_string("""
    defmodule #{inspect(mod)} do
      use Phoenix.LiveView
      use LiveVueContract

      @impl true
      def render(assigns), do: ~H|<.vue v-component="Board" />|

      @impl true
      def handle_event(_event, _params, socket), do: {:noreply, socket}
    end
    """)

    mod
  end

  # handle_event in a separate process, as a LiveView started by live/2 runs it
  def push(mod, params) do
    Task.async(fn ->
      Events.rendered("Board")

      try do
        mod.handle_event("save", params, %Phoenix.LiveView.Socket{})
      rescue
        e in ArgumentError -> {:raised, e}
      end
    end)
    |> Task.await()
  end
end

defmodule LiveVueContract.ValidateModeWarnTest do
  use ExUnit.Case, async: true
  import LiveVueContract.ValidateModeCase

  setup_all do
    contract!()
    :ok
  end

  test "put_validate(:warn): an invalid payload is logged in this test's processes" do
    mod = live_view()
    LiveVueContract.put_validate(:warn)
    assert LiveVueContract.validate_mode() == :warn

    {_, log} =
      ExUnit.CaptureLog.with_log(fn ->
        for _ <- 1..rounds(), do: assert({:noreply, _} = push(mod, %{"id" => "1"}))
      end)

    assert log =~ ~s|the payload of pushEvent("save") to #{inspect(mod)}|
    assert log =~ "/id: expected number"
  end
end

defmodule LiveVueContract.ValidateModeRaiseTest do
  use ExUnit.Case, async: true
  import LiveVueContract.ValidateModeCase

  setup_all do
    contract!()
    :ok
  end

  test "without put_validate the same payload raises while the other test runs with :warn" do
    mod = live_view()
    assert LiveVueContract.validate_mode() == true

    for _ <- 1..rounds() do
      assert {:raised, %ArgumentError{message: message}} = push(mod, %{"id" => "1"})
      assert message =~ "/id: expected number"
    end
  end
end
