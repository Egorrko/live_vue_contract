defmodule LiveVueContract.Types do
  @moduledoc """
  Checks a value of the server against an exported TypeScript type.

  Props and events are found by themselves; what reaches the page another way (the answer of a
  library's own event, a `push_event`) has a type the page only believes in. Name the files
  that export such types:

      config :live_vue_contract, types: ["assets/lib/wire/*.ts"]

  The compiler writes their schemas to `assets/vue/contract.types.json` (the contract's path with
  `.types`), and the server checks what it sends:

      # assets/lib/wire/rank.ts: export type Rank = { id: string; name: string }
      LiveVueContract.Types.check!("Rank", rank, "push_event rank")

  A mismatch raises or logs as that of props does (`:validate`, `:strict`,
  `LiveVueContract.put_validate/1`); in a release nothing is checked. Generic types are left out.
  """

  alias LiveVueContract.{Events, Report, Schema}

  @doc "Path of the file with the schemas, beside the contract."
  def path, do: Path.rootname(Schema.path()) <> ".types.json"

  @doc """
  Checks `value`, as the JSON it becomes, against the exported type `name`; `subject` names it in
  the message. `at:` goes into the type by keys: `["create_team", "data"]`.

  Returns `:ok` when nothing is known: no `:types` in the config, validation off. A type or a key
  that the files do not have is logged once.
  """
  @spec check!(String.t(), term(), String.t(), at: [String.t()]) :: :ok
  def check!(name, value, subject, opts \\ []) do
    at = Keyword.get(opts, :at, [])

    with true <- LiveVueContract.validate_mode() != false,
         {types, defs} <- load() do
      case find(types[name], at, defs) do
        nil ->
          Report.warn_once(
            {__MODULE__, name, at},
            "#{subject} is not checked: no type #{Enum.join([name | at], ".")} in #{path()}"
          )

        schema ->
          schema
          |> Schema.validate(Events.wire(value), defs)
          |> Report.raise_or_warn!(subject, "the type #{Enum.join([name | at], ".")}")
      end
    else
      _ -> :ok
    end
  end

  defp find(nil, _at, _defs), do: nil
  defp find(%{"$ref" => name}, [_ | _] = at, defs), do: find(defs[name], at, defs)
  defp find(schema, [], _defs), do: schema
  defp find(%{"properties" => props}, [key | at], defs), do: find(props[key], at, defs)
  defp find(_schema, _at, _defs), do: nil

  # parsed again when the generator has rewritten it under a running server
  defp load do
    path = path()

    case File.stat(path) do
      {:ok, %{mtime: mtime, size: size}} -> load(path, {mtime, size})
      {:error, _} -> nil
    end
  end

  defp load(path, stamp) do
    case :persistent_term.get({__MODULE__, path}, nil) do
      {^stamp, loaded} ->
        loaded

      _ ->
        %{"types" => types, "$defs" => defs} = path |> File.read!() |> JSON.decode!()
        :persistent_term.put({__MODULE__, path}, {stamp, {types, defs}})
        {types, defs}
    end
  end
end
