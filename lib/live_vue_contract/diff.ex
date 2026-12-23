defmodule LiveVueContract.Diff do
  @moduledoc """
  Checks that LiveVue's props diff is built against what the client holds.

  On an update LiveVue sends a JSON patch per changed prop: `Jsonpatch.diff(old, new)`, where
  `old` is what LiveView keeps in `__changed__` for that attribute. For an attribute that reads
  one assign (`rows={Enum.map(@rows, &row/1)}`, `id={@chat && @chat.id}`, `f(@found)`) and
  whose assign was a list, map or tuple, that is **the assign's previous value, not the prop's**.
  Then either

  - the old value holds a struct without `LiveVue.Encoder` and the LiveView crashes
    (`Protocol.UndefinedError` inside `Jsonpatch.diff`), or
  - the patch is computed against another document than the client's, and the client's props
    silently go wrong (or the client fails to apply it).

  Tests usually run with `enable_props_diff: false`, so neither shows up there; this check runs
  with the render-time validation regardless of that setting. It remembers, per component, the
  encoded props it saw on the last render (in the LiveView process) and compares each old value
  LiveVue will diff against with them.

  A LiveVue that remembers the props it sent (`LiveVue.SentProps`) does not take the old value from
  `__changed__` on trust, so with it there is nothing to check.
  """

  @doc "Problems `{:error, path, message}` for the props of this render; remembers them."
  @spec check(map(), map()) :: [{:error, String.t(), String.t()}]
  def check(assigns, props) do
    if Code.ensure_loaded?(LiveVue.SentProps), do: [], else: compare(assigns, props)
  end

  defp compare(%{__changed__: changed} = assigns, props) when is_map(changed) do
    key = {__MODULE__, Map.get(assigns, :id) || Map.get(assigns, :"v-component")}
    sent = Process.get(key, %{})

    problems =
      if Map.get(assigns, :"v-diff") == false,
        do: [],
        else: Enum.flat_map(props, fn {name, _value} -> problem(name, changed, sent) end)

    Process.put(key, Map.merge(sent, encode(props)))
    problems
  end

  defp compare(assigns, props) do
    key = {__MODULE__, Map.get(assigns, :id) || Map.get(assigns, :"v-component")}
    Process.put(key, encode(props))
    []
  end

  defp problem(name, changed, sent) do
    with old when old not in [nil, true] <- Map.get(changed, name),
         {:ok, client} <- Map.fetch(sent, name) do
      case encode_one(old) do
        {:error, module} ->
          [{:error, "/#{name}", crash(module)}]

        {:ok, ^client} ->
          []

        {:ok, _other} ->
          [{:error, "/#{name}", other_base()}]
      end
    else
      _ -> []
    end
  end

  defp encode(props) do
    for {name, value} <- props,
        {:ok, encoded} <- [encode_one(value)],
        into: %{},
        do: {name, encoded}
  end

  defp encode_one(value) do
    {:ok, LiveVue.Encoder.encode(value)}
  rescue
    error in Protocol.UndefinedError -> {:error, struct_name(error.value)}
  end

  defp struct_name(%{__struct__: module}), do: inspect(module)
  defp struct_name(value), do: inspect(value, limit: 3, printable_limit: 60)

  defp crash(module) do
    "LiveVue diffs this prop against the previous value of the assign it is computed from, " <>
      "which holds %#{module}{} without LiveVue.Encoder: the LiveView crashes on this update " <>
      "when props diff is on (test configs usually turn it off). " <> fix()
  end

  defp other_base do
    "LiveVue diffs this prop against the previous value of the assign it is computed from, " <>
      "not against the value the client got last render: with props diff on the client's " <>
      "copy goes wrong or the patch fails. " <> fix()
  end

  defp fix,
    do:
      "Compute the prop into its own assign (plain data) and pass it as is, or pass a " <>
        "struct-free assign directly"
end
