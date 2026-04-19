_intercept_mode = False

def is_intercepting() -> bool:
    return _intercept_mode

def set_intercept(value: bool):
    global _intercept_mode
    _intercept_mode = value
