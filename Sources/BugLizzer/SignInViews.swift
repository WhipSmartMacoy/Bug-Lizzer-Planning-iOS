import SwiftUI

struct SignInView: View {
    @Environment(Store.self) private var store
    @State private var email = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var busy = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "fork.knife.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(Palette.green)
            Text("Bug-Lizzer Planning").font(.largeTitle.bold())

            if !codeSent {
                Text("Sign in with your email. We'll send you a sign-in code, no password needed.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                TextField("you@example.com", text: $email)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task {
                        busy = true
                        codeSent = await store.sendCode(to: email.trimmingCharacters(in: .whitespaces))
                        busy = false
                    }
                } label: {
                    Text("Email me a code").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || !email.contains("@"))
            } else {
                Text("Check **\(email)** for the code from the email and type it here.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                TextField("Code", text: $code)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .font(.title2.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task {
                        busy = true
                        await store.verify(email: email.trimmingCharacters(in: .whitespaces),
                                           code: code.trimmingCharacters(in: .whitespaces))
                        busy = false
                    }
                } label: {
                    Text("Sign in").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(busy || code.count < 6)
                Button("Use a different email") { codeSent = false; code = "" }
                    .font(.footnote)
            }
            if busy { ProgressView() }
            Spacer(); Spacer()
        }
        .padding(28)
    }
}

struct NamePromptView: View {
    @Environment(Store.self) private var store
    let email: String
    @State private var name = ""

    var body: some View {
        VStack(spacing: 18) {
            Text("Welcome!").font(.largeTitle.bold())
            Text("Signed in as \(email). What should the household call you?")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            TextField("Your name or nickname", text: $name)
                .textFieldStyle(.roundedBorder)
            Button {
                Task { await store.join(name: String(name.trimmingCharacters(in: .whitespaces).prefix(30))) }
            } label: {
                Text("Join the household").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Sign out") { Task { await store.signOut() } }.font(.footnote)
        }
        .padding(28)
    }
}

struct WaitingView: View {
    @Environment(Store.self) private var store
    let name: String

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "hourglass").font(.system(size: 48)).foregroundStyle(.secondary)
            Text("Almost in").font(.largeTitle.bold())
            Text("Thanks, \(name). Someone already in the household needs to approve you under **Household**. This screen updates on its own once they do.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Button("Check again") { Task { await store.start() } }
                .buttonStyle(.bordered)
            Button("Sign out") { Task { await store.signOut() } }.font(.footnote)
        }
        .padding(28)
    }
}
