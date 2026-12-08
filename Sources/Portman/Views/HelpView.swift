import SwiftUI

/// In-panel Help sheet. Presented the same way as `ProcessDetailView` — same
/// frame, same glass background, Back button and Escape to dismiss — so it
/// reads as part of the panel rather than a separate app.
///
/// Every visual token here (badges, colours, icons) is the *real* component the
/// list uses, so the explanations cannot drift from what the user sees.
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    var body: some View {
        ZStack {
            GlassBackground().ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Divider().opacity(0.4)

                ScrollView {
                    VStack(spacing: 16) {
                        introSection
                        rowAnatomySection
                        statesSection
                        protocolsSection
                        findingSection
                        managingSection
                        detailsSection
                        freshnessSection
                        questionsSection
                        footer
                    }
                    .padding(20)
                }
            }
        }
        .frame(width: 420, height: 500)
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Back")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction) // Escape also dismisses
            .help("Back to port list")

            Spacer()

            Text("Help")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Close")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: - Intro

    private var introSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "network.badge.shield.half.filled")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(
                        LinearGradient(colors: [.blue, .cyan], startPoint: .top, endPoint: .bottom)
                    )
                Text("Every network port open on your Mac, and which app is holding it.")
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("The number beside the menu bar icon is how many ports are in use right now. Click the icon to open this panel; it stays put while you work in other apps. Click the icon again, click outside it, or press Escape to close it.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 14, padding: 16)
    }

    // MARK: - Row anatomy

    private var rowAnatomySection: some View {
        HelpSection(title: "Reading a row", icon: "list.bullet.rectangle") {
            VStack(alignment: .leading, spacing: 12) {
                exampleRow

                VStack(alignment: .leading, spacing: 9) {
                    LegendRow(explanation: "The port number the app is using.") {
                        Text(verbatim: "3000")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                    }
                    LegendRow(explanation: "The protocol — blue for TCP, orange for UDP.") {
                        PillBadge(text: "TCP", color: .blue)
                    }
                    LegendRow(explanation: "The app's own icon, so you can recognise it at a glance.") {
                        Image(systemName: "app.dashed")
                            .font(.system(size: 15))
                            .foregroundStyle(.secondary)
                    }
                    LegendRow(explanation: "The program's name, and the process ID macOS gave it.") {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: "node")
                                .font(.system(size: 11, weight: .medium))
                            Text(verbatim: "PID 4821")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                    LegendRow(explanation: "What the connection is doing. See below.") {
                        PillBadge(text: "LISTEN", color: .green)
                    }
                }
            }
        }
    }

    /// A stand-in for a real list row, built from the same pieces. Deliberately
    /// inert: no hover, no actions, nothing to click by mistake.
    private var exampleRow: some View {
        HStack(spacing: 10) {
            Text(verbatim: "3000")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .frame(width: 48, alignment: .trailing)
            PillBadge(text: "TCP", color: .blue)
            HStack(spacing: 5) {
                Image(systemName: "app.dashed")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: "node")
                        .font(.system(size: 12, weight: .medium))
                    Text(verbatim: "PID 4821")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PillBadge(text: "LISTEN", color: .green)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.white.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.white.opacity(0.18), lineWidth: 0.5)
                )
        )
    }

    // MARK: - Connection states

    private var statesSection: some View {
        HelpSection(title: "Connection states", icon: "arrow.triangle.branch") {
            VStack(alignment: .leading, spacing: 9) {
                colourKey

                Divider().opacity(0.3)

                ForEach(ConnectionState.glossary) { entry in
                    LegendRow(explanation: entry.meaning, leadingWidth: 92) {
                        PillBadge(text: entry.name, color: entry.color)
                    }
                }

                Divider().opacity(0.3)

                Text("UDP rows show no state badge. UDP has no connections to be in a state — it just sends.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The badge colour is triage, so say what the four colours mean before
    /// listing eleven states. Swatches are drawn from the glossary itself.
    private var colourKey: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("The colour tells you whether to care:")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                colourSwatch(.green, "serving")
                colourSwatch(.cyan, "in use")
                colourSwatch(.orange, "worth a look")
                colourSwatch(.gray, "clears itself")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func colourSwatch(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color.opacity(0.85))
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Protocols

    private var protocolsSection: some View {
        HelpSection(title: "TCP and UDP", icon: "network") {
            VStack(alignment: .leading, spacing: 9) {
                LegendRow(explanation: "Connections that are set up, acknowledged and closed. Web servers, databases, SSH.") {
                    PillBadge(text: "TCP", color: .blue)
                }
                LegendRow(explanation: "Fire-and-forget messages with no connection to track. DNS lookups, video calls, device discovery.") {
                    PillBadge(text: "UDP", color: .orange)
                }
            }
        }
    }

    // MARK: - Finding

    private var findingSection: some View {
        HelpSection(title: "Finding a port", icon: "magnifyingglass") {
            VStack(alignment: .leading, spacing: 9) {
                LegendRow(explanation: "Type in the search field to narrow the list. It matches port numbers, app names, addresses and protocol at once — so \"3000\", \"node\" and \"udp\" all work.", leadingWidth: 22) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                LegendRow(explanation: "Sort the list by port number, app name or protocol.", leadingWidth: 22) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Managing

    private var managingSection: some View {
        HelpSection(title: "Freeing up a port", icon: "xmark.circle") {
            VStack(alignment: .leading, spacing: 9) {
                Text("Hover over a row to reveal its buttons, or right-click it for the same choices.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                LegendRow(explanation: "Open Process Details for the app holding this port.", leadingWidth: 22) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(.blue)
                }
                LegendRow(explanation: "Quit the app that is using the port, which frees it.", leadingWidth: 22) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.red)
                }

                Divider().opacity(0.3)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Portman always asks before quitting anything, and offers two ways to do it:")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LegendRow(explanation: "Asks the app to shut down properly. It saves and cleans up first. Try this one.", leadingWidth: 74) {
                        Text("Kill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.red)
                    }
                    LegendRow(explanation: "Stops the app immediately. Nothing gets saved. Use it when the app is stuck.", leadingWidth: 74) {
                        Text("Kill (force)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.red)
                    }
                }
            }
        }
    }

    // MARK: - Details sheet

    private var detailsSection: some View {
        HelpSection(title: "In Process Details", icon: "info.circle") {
            VStack(alignment: .leading, spacing: 9) {
                LegendRow(explanation: "The share of one CPU the process has used over roughly the last minute — a decaying average, not what it is doing this second.", leadingWidth: 74) {
                    fieldLabel("CPU avg")
                }
                LegendRow(explanation: "Physical memory the process currently occupies.", leadingWidth: 74) {
                    fieldLabel("Memory")
                }
                LegendRow(explanation: "The account the process runs as.", leadingWidth: 74) {
                    fieldLabel("User")
                }
                LegendRow(explanation: "Where the program lives on disk. The folder button reveals it in Finder.", leadingWidth: 74) {
                    fieldLabel("Path")
                }
                LegendRow(explanation: "Every port this same process is holding, not just the one you clicked.", leadingWidth: 74) {
                    fieldLabel("All Ports")
                }
                LegendRow(explanation: "The full command the process was started with — useful for telling two copies of the same program apart.", leadingWidth: 74) {
                    fieldLabel("Arguments")
                }
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    // MARK: - Freshness

    private var freshnessSection: some View {
        HelpSection(title: "Staying up to date", icon: "clock.arrow.circlepath") {
            VStack(alignment: .leading, spacing: 9) {
                LegendRow(explanation: "A green pulse in the footer means Portman is watching. Beside it: how many ports are listed, and the time of the last check.", leadingWidth: 22) {
                    PulseDot(color: .green)
                }
                LegendRow(explanation: "Checks every 5 seconds while the panel is open, and every 30 seconds when it is closed, to keep the menu bar count honest without using much power.", leadingWidth: 22) {
                    Image(systemName: "timer")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                LegendRow(explanation: "Checking pauses while you have a dialog or Process Details open, so nothing shifts under your cursor. Click here to check again straight away.", leadingWidth: 22) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Questions

    private var questionsSection: some View {
        HelpSection(title: "Common questions", icon: "questionmark.circle") {
            VStack(alignment: .leading, spacing: 12) {
                QuestionRow(
                    question: "Why don't I see ports I know are open?",
                    answer: "macOS only reveals sockets belonging to your own account, and Portman deliberately runs without special privileges. Ports held by system services or another user stay hidden."
                )
                QuestionRow(
                    question: "Why couldn't Portman quit a process?",
                    answer: "Most often the process belongs to another account — usually root — and your account isn't allowed to stop it. The message says which reason applied."
                )
                QuestionRow(
                    question: "Is it safe to quit anything in the list?",
                    answer: "Quitting a process closes its port, and whatever the app was doing stops with it. Prefer Kill over Kill (force) so the app can save first, and leave anything you don't recognise alone."
                )
                QuestionRow(
                    question: "Why do ports keep appearing and disappearing?",
                    answer: "Short-lived connections open and close constantly, and closed ones linger in TIME_WAIT for a moment. Ports in LISTEN are the stable ones."
                )
                QuestionRow(
                    question: "The same app is listed several times. Why?",
                    answer: "One row per port. An app holding four ports appears four times — open Process Details and look at All Ports to see them together."
                )
            }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        VStack(spacing: 3) {
            if let version {
                Text(verbatim: "Portman \(version)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Text("Built by ORG42")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 2)
    }
}

// MARK: - Section shell

private struct HelpSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 12, padding: 14)
    }
}

// MARK: - "visual token → what it means" row

/// The left column holds the real UI element being explained, so the reader
/// matches it against the list by eye instead of by description.
private struct LegendRow<Leading: View>: View {
    let explanation: String
    var leadingWidth: CGFloat = 60
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            leading()
                .frame(width: leadingWidth, alignment: .leading)
            Text(explanation)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - FAQ entry

private struct QuestionRow: View {
    let question: String
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(question)
                .font(.system(size: 11.5, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(answer)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
