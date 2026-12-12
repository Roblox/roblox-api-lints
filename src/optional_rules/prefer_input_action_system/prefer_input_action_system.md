# prefer_input_action_system

This lint rule checks for uses of `ContextActionService` in favor of the Input Action System.

| Severity | Default |
|---|---|
| info | off |

## Why this is discouraged

`ContextActionService` binds actions imperatively in script and splits keyboard, gamepad, and mobile touch controls across ad-hoc callbacks. The Input Action System (`InputContext`, `InputAction`, and `InputBinding`) defines actions declaratively in the data model with built-in priority contexts, input sinking, multi-device bindings, and `InputActionLabel` prompts.

`ContextActionService` is not deprecated, so `deprecated_api` does not report it. This rule is optional for teams standardizing new code and coding agents on the Input Action System.

## Example violations

`prefer_input_action_system` will report the following:

```luau
local ContextActionService = game:GetService("ContextActionService")
ContextActionService:BindAction("Jump", handleJump, true, Enum.KeyCode.Space)
```

You should instead define an `InputContext` with an `InputAction` and `InputBinding` instances and connect to `InputAction.Pressed` / `InputAction.Released`:

```luau
local jumpAction: InputAction = inputContext:WaitForChild("Jump") :: InputAction
jumpAction.Pressed:Connect(handleJump)
```

## Not reported

- Other input services such as `UserInputService`.
- Calling `ContextActionService` methods on a local whose `GetService` retrieval was already reported, to avoid duplicate diagnostics on the same binding.