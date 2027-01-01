defmodule JidoStudio.MixProject do
  use Mix.Project

  @version "1.0.0"
  @source_url "https://github.com/agentjido/jido_studio"
  @description "Embeddable agent studio for Jido - a standalone LiveView dashboard for managing and debugging AI agents"

  def project do
    [
      app: :jido_studio,
      version: @version,
      # Supported runtimes start at Elixir 1.19 on Erlang/OTP 27.
      elixir: "~> 1.19",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      name: "Jido Studio",
      description: @description,
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      docs: docs(),
      aliases: aliases(),
      dialyzer: [
        plt_local_path: "priv/plts/project.plt",
        plt_core_path: "priv/plts/core.plt",
        plt_add_apps: [:mix]
      ]
    ]
  end

  def application do
    [mod: {JidoStudio.Application, []}, extra_applications: [:logger]]
  end

  defp deps do
    [
      {:phoenix, "~> 1.7"},
      {:phoenix_live_view, "~> 1.0"},
      {:jido, "~> 3.0.0-beta.3", optional: true},
      # Test beta.3 with the current catalog until Jido accepts Zoi 0.20.
      # A package cannot impose a dependency override on its hosts.
      {:zoi, "0.20.1", only: [:dev, :test], override: true},

      # Dev & Test
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.34", only: :dev, runtime: false},
      {:git_ops, "~> 2.9", only: :dev, runtime: false},
      {:lazy_html, "~> 0.1", only: :test},
      {:mix_audit, "~> 2.1", only: :dev, runtime: false},
      {:mix_test_watch, "~> 1.0", only: [:dev, :test], runtime: false},
      {:plumbline, "1.0.0-rc.3", only: plumbline_envs(), runtime: false}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  # Plumbline requires Elixir 1.20. Keep the dependency in the lock on older versions.
  defp plumbline_envs do
    if Version.match?(System.version(), "~> 1.20"), do: [:dev, :test], else: []
  end

  defp package do
    [
      files: [
        "lib",
        "mix.exs",
        "README.md",
        "docs/guides/migrating-to-v3.md",
        "usage-rules.md",
        "CHANGELOG.md",
        "LICENSE"
      ],
      maintainers: ["Mike Hostetler"],
      licenses: ["Apache-2.0"],
      links: %{
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md",
        "Documentation" => "#{@source_url}/tree/main/docs",
        "GitHub" => @source_url,
        "Website" => "https://agentjido.xyz"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: [
        {"README.md", title: "Home"},
        {"docs/guides/migrating-to-v3.md", title: "Migrating to Jido v3"},
        {"CHANGELOG.md", title: "Changelog"},
        {"usage-rules.md", title: "Usage Rules"},
        {"LICENSE", title: "License"}
      ],
      groups_for_modules: [
        Mounting: [JidoStudio, JidoStudio.Router, JidoStudio.Access],
        Definitions: [
          JidoStudio.DefinitionComponents,
          JidoStudio.DefinitionGraph,
          JidoStudio.DefinitionSnapshot
        ]
      ]
    ]
  end

  defp aliases do
    [
      q: ["quality"],
      quality: [
        "format --check-formatted",
        "compile --warnings-as-errors",
        "credo --min-priority higher",
        "dialyzer"
      ]
    ]
  end
end
