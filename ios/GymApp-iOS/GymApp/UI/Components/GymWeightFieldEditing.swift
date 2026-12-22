import SwiftUI
import UIKit

/// Editing behavior of the weight and reps fields: when it gains focus the whole value is
/// selected, so typing replaces it ("0" then "60" gives "60", not "060"); typed leading zeros are
/// stripped as a safety net (reps also drop non-digits). Applies only while `isFocused` is true, so other text fields are untouched.
private struct GymWeightFieldEditing: ViewModifier {
    let isFocused: Bool
    let normalize: (String) -> String

    func body(content: Content) -> some View {
        content
            .onChange(of: isFocused) { _, focused in
                guard focused else { return }
                // The field becomes first responder after this update; select once it is.
                DispatchQueue.main.async {
                    UIApplication.shared.sendAction(
                        #selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil
                    )
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidChangeNotification)) { note in
                guard isFocused, let field = note.object as? UITextField, field.isFirstResponder,
                      let text = field.text else { return }
                let normalized = normalize(text)
                guard normalized != text else { return }
                field.text = normalized
                field.sendActions(for: .editingChanged)
            }
    }
}

extension View {
    /// Selects the weight on focus and strips typed leading zeros while `isFocused`.
    func gymWeightFieldEditing(isFocused: Bool) -> some View {
        modifier(GymWeightFieldEditing(isFocused: isFocused, normalize: GymNumericInputNormalizer.normalize))
    }

    /// Selects the reps on focus and keeps typed text to digits while `isFocused`.
    func gymRepsFieldEditing(isFocused: Bool) -> some View {
        modifier(GymWeightFieldEditing(isFocused: isFocused, normalize: GymRepsFieldFormat.sanitize))
    }
}

/// A number field that writes `value` while the user types, so Save, Start or Close tapped with
/// the keyboard still up read what is on screen (`TextField(value:format:)` commits only when
/// editing ends). The text is tidied to the value when the field loses focus. While the text is
/// blank or invalid the value goes back to the one the field had when it gained focus.
struct GymNumberTextField<Value: Equatable>: View {
    @Binding private var value: Value
    private let isFocused: Bool
    private let format: (Value) -> String
    private let parse: (String) -> Value?
    @State private var text: String
    /// The value from before this edit, restored while the typed text means no number.
    @State private var initial: Value?
    /// The value the field itself wrote last; any other change came from outside (steppers, voice).
    @State private var written: Value?

    init(
        value: Binding<Value>,
        isFocused: Bool,
        format: @escaping (Value) -> String,
        parse: @escaping (String) -> Value?
    ) {
        _value = value
        self.isFocused = isFocused
        self.format = format
        self.parse = parse
        _text = State(initialValue: format(value.wrappedValue))
    }

    var body: some View {
        TextField(
            "0",
            text: Binding(
                get: { text },
                set: { typed in
                    text = typed
                    if let committed = GymNumberFieldCommit.value(
                        typed: typed, current: value, initial: initial, parse: parse
                    ) {
                        written = committed
                        value = committed
                    }
                }
            )
        )
        .onChange(of: value) { _, newValue in
            guard newValue != written else { return }
            written = nil
            if isFocused { initial = newValue }
            if GymNumberFieldCommit.needsRewrite(text, for: newValue, parse: parse) {
                text = format(newValue)
            }
        }
        .onChange(of: isFocused, initial: true) { _, focused in
            initial = focused ? value : nil
            written = nil
            if !focused { text = format(value) }
        }
    }
}
