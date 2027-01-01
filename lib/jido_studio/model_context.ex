defmodule JidoStudio.ModelContext do
  @moduledoc false
  use Phoenix.Component

  import JidoStudio.Components

  attr :context, :any, required: true
  attr :path, :string, required: true
  attr :attempt, :any, required: true
  attr :compare, :any, required: true

  @doc "Renders one or two local model attempts from a single selected Turn."
  @spec inspector(map()) :: Phoenix.LiveView.Rendered.t()
  def inspector(assigns) do
    ~H"""
    <.card id="studio-model-context" role="region" aria-labelledby="studio-model-context-title">
      <h2 id="studio-model-context-title">Model context</h2>
      <%= case @context do %>
        <% :missing -> %>
          <p id="studio-context-missing">
            No report was recorded. This turn may have made no model calls, or the host may not support context reports.
          </p>
        <% :rejected -> %>
          <p id="studio-context-rejected">Studio could not verify the reports for this turn.</p>
        <% :expired -> %>
          <p id="studio-context-expired">
            These reports expired. Studio keeps details for the last 64 settled turns on this node.
          </p>
        <% %{attempts: attempts, truncated: truncated} -> %>
          <p :if={@context[:rejected]} id="studio-context-rejected">
            Studio could not verify all reports. Some attempts are missing.
          </p>
          <p :if={truncated}>Only the last eight attempts are available.</p>
          <.comparison attempts={attempts} path={@path} attempt={@attempt} compare={@compare} />
      <% end %>
    </.card>
    """
  end

  attr :attempts, :list, required: true
  attr :path, :string, required: true
  attr :attempt, :any, required: true
  attr :compare, :any, required: true

  defp comparison(assigns) do
    # Query strings select positions only in the authorized Turn's bounded list.
    choices = Enum.with_index(assigns.attempts, 1)
    chosen = selection(choices, assigns.attempt) || 1
    compare = selection(choices, assigns.compare)
    visible = for n <- Enum.uniq([chosen, compare]), n, do: {Enum.at(assigns.attempts, n - 1), n}
    assigns = assign(assigns, choices: choices, chosen: chosen, visible: visible)

    ~H"""
    <nav class="studio-context-choices" aria-label="Model attempts">
      <div :for={{report, index} <- @choices} class="studio-context-choice">
        <.link
          id={"studio-context-show-#{index}"}
          patch={"#{@path}&attempt=#{index}"}
          aria-current={if index == @chosen, do: "true"}
        >
          Call {report.model_call} · Attempt {report.model_attempt}
        </.link>
        <.link
          :if={index != @chosen}
          id={"studio-context-compare-#{index}"}
          aria-label={"Compare with call #{report.model_call}, attempt #{report.model_attempt}"}
          patch={"#{@path}&attempt=#{@chosen}&compare=#{index}"}
        >
          Compare
        </.link>
      </div>
    </nav>
    <div class={["studio-context-reports", length(@visible) == 2 && "studio-instance-panels"]}>
      <.attempt :for={{report, index} <- @visible} report={report} index={index} />
    </div>
    """
  end

  defp selection(choices, value) do
    Enum.find_value(choices, fn {_, index} -> if Integer.to_string(index) == value, do: index end)
  end

  attr :report, :map, required: true
  attr :index, :integer, required: true

  defp attempt(assigns) do
    ~H"""
    <section id={"studio-context-attempt-#{@index}"} class="studio-context-attempt">
      <div class="studio-card-header">
        <h3>Call {@report.model_call} · Attempt {@report.model_attempt}</h3>
        <.badge variant={if @report.stage == :invoked, do: :success, else: :info}>
          {stage(@report.stage)}
        </.badge>
      </div>
      <p>Thread revision {@report.thread_rev || "unavailable"}</p>
      <p :if={@report.stage != :invoked} class="studio-context-stop">
        Client was not invoked. {limit(@report.budget)}
      </p>
      <p :if={@report.stage == :invoked}>The client may still have returned an error.</p>
      <div class="studio-context-sizes">
        <.summary label="Projected" summary={@report.projected} />
        <.summary label="Prepared" summary={@report.prepared} />
      </div>
      <p :if={@report.projected.messages == 0} id={"studio-context-empty-#{@index}"}>
        The projected context was empty.
      </p>
      <p :if={@report.operations != []}>
        <span :for={op <- @report.operations} class="studio-context-operation">
          <code>{op.name}</code> {if op.changed, do: "changed", else: "unchanged"}
        </span>
      </p>
      <p :if={@report.details != :complete}>
        {if @report.details == :partial,
          do: "Some entry changes are unknown.",
          else: "Entry details are unavailable."}
      </p>
      <p :if={@report.truncated} id={"studio-context-truncated-#{@index}"}>
        Truncated report. Showing {length(@report.entries)} of {@report.entry_count} entries.
      </p>
      <div
        :if={@report.entries != []}
        class="studio-table-scroll"
        tabindex="0"
        role="region"
        aria-label="Thread decisions"
      >
        <table id={"studio-context-entries-#{@index}"} class="studio-table">
          <caption>Thread entries · estimated local bytes</caption>
          <thead>
            <tr>
              <th scope="col">Entry</th><th scope="col">Selection</th><th scope="col">Change</th><th scope="col">
                Bytes
              </th>
            </tr>
          </thead>
          <tbody>
            <tr
              :for={entry <- @report.entries}
              id={"studio-context-attempt-#{@index}-entry-#{entry.seq}"}
              class={[entry.change in [:shortened, :removed, :changed] && "studio-context-changed"]}
            >
              <th scope="row">#{entry.seq} {label(entry.role)}</th>
              <td>
                {label(entry.state)}
                <div :if={entry.reason != :projected}>{reason(entry.reason)}</div>
              </td>
              <td>{if entry.state == :excluded, do: "—", else: label(entry.change)}</td>
              <td>{entry.before_bytes || "—"} → {entry.after_bytes || "—"}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
    """
  end

  attr :label, :string, required: true
  attr :summary, :any, required: true

  defp summary(assigns) do
    ~H"""
    <div>
      <h4>{@label}</h4>
      <%= if @summary do %>
        <p>{@summary.messages} {if @summary.messages == 1, do: "message", else: "messages"}</p>
        <dl aria-label={@label <> " bytes by role"}>
          <div :for={{role, bytes} <- Enum.sort(@summary.bytes_by_role)}>
            <dt>{label(role)}</dt><dd>{bytes} B</dd>
          </div>
        </dl>
      <% else %>
        <p>Request not prepared</p>
      <% end %>
    </div>
    """
  end

  defp stage(:invoked), do: "Client invoked"
  defp stage(:prepared), do: "Prepared"
  defp stage(:projected), do: "Projected only"
  defp stage(:replayed), do: "Replayed"

  defp limit(nil), do: nil
  defp limit(:model_calls), do: "Model call limit reached."
  defp limit(:elapsed_ms), do: "Time limit reached."
  defp limit(:closed), do: "The shared budget closed."

  defp limit(value) when value in [:cost_unavailable, :usage_unavailable, :unknown],
    do: "Budget check stopped this call."

  defp limit(value), do: "#{label(value)} limit reached."

  defp reason(:request_not_completed), do: "Request did not complete"
  defp reason(:incomplete_tool_exchange), do: "Incomplete tool exchange"
  defp reason(:outside_context_window), do: "Outside context window"
  defp reason(:not_eligible), do: "Ineligible entry"
  defp reason(_), do: "Reason unavailable"

  defp label(nil), do: ""

  defp label(value),
    do: value |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()
end
