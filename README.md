# AutoCpp (`auto_cpp`)

**A Godot 4.4.1 plugin to automatically compile, hot reload, and package C++ code inside your project.**

Drop `.h` and `.cpp` files anywhere in your Godot project, click **Build C++** in the editor, and use your C++ nodes immediately. No SCons, no CMake, no Visual Studio installation, and no manual `register_types.cpp` boilerplate.

---

## Features

* **Zero-Config C++ Toolchain:** Powered by a bundled [Zig](https://ziglang.org) compiler (`zig c++`), giving you a self-contained C++ compiler out of the box without installing MSVC, MinGW, Python, or SCons.
* **Automatic Class Registration:** Scans your project for `GDCLASS(...)` definitions and automatically generates `reg.cpp` before compiling. Just write your class and hit build.
* **One-Click Editor Build & Hot Reload:** Click **Build C++** directly inside the Godot 4.4.1 Editor to compile `auto_cpp_user.dll` into `.godot/auto_cpp` and hot-reload your changes without restarting.
* **Automatic Export Packaging:** Hooks into Godot's export pipeline to automatically grab your latest compiled binary and ship it alongside your game executable.
* **Editor & Tool Support:** Supports `// @tool` classes out of the box so your C++ nodes can run live inside the Godot viewport.

---

## Quickstart

### 1. Installation
1. Download or clone this repository into your Godot 4.4.1 project's `addons/` folder:
   ```text
   res://addons/auto_cpp/
   ```
2. Open your project in **Godot 4.4.1**.
3. Go to **Project → Project Settings → Plugins** and enable **AutoCpp**.
4. A **Build C++** button will appear in the top editor toolbar.

---

### 2. Create Your First C++ Node
Drop a `.h` and `.cpp` file anywhere inside your project (for example, `res://src/fast_counter.h` and `res://src/fast_counter.cpp`):

**`src/fast_counter.h`**
```cpp
#pragma once

#include <godot_cpp/classes/node.hpp>

using namespace godot;

class FastCounter : public Node {
    GDCLASS(FastCounter, Node)

private:
    int count = 0;

protected:
    static void _bind_methods();

public:
    void increment();
    int get_count() const;
};
```

**`src/fast_counter.cpp`**
```cpp
#include "fast_counter.h"
#include <godot_cpp/core/class_db.hpp>

void FastCounter::_bind_methods() {
    ClassDB::bind_method(D_METHOD("increment"), &FastCounter::increment);
    ClassDB::bind_method(D_METHOD("get_count"), &FastCounter::get_count);
}

void FastCounter::increment() {
    count++;
}

int FastCounter::get_count() const {
    return count;
}
```

---

### 3. Build & Use in GDScript
1. Click **Build C++** in the Godot editor toolbar.
2. Wait for compilation and hot-reload to complete in the Output panel.
3. Add `FastCounter` via the **Create New Node** dialog—or instantiate it directly in GDScript:

```gdscript
extends Node

func _ready() -> void:
    var counter := FastCounter.new()
    add_child(counter)
    counter.increment()
    print(counter.get_count()) # Prints: 1
```

---

## Exporting Your Game

1. Click **Build C++** once before exporting so there is a fresh DLL in `.godot/auto_cpp`.
2. Export your project normally via **Project → Export**.
3. Check the Output log for `[AutoCpp] Export: shipping ...` to verify the DLL was copied.

Your exported build folder will look like this:
```text
YourGame/
├── YourGame.exe
├── YourGame.pck
├── libauto_cpp.dll
└── auto_cpp_user.dll
```

---

## Tips

* **Editor Execution (`@tool`):** Just like GDScript, C++ nodes do not run `_process` or `_ready` inside the editor unless marked for tool execution. Add `// @tool` to your header if your node needs to run in the editor.
* **Include Order:** If you hit a compiler error after adding a new class, verify that all required Godot headers (`<godot_cpp/classes/...>`) are included in your `.h` or `.cpp` file.
* **Coarse API Boundaries:** Crossing the GDScript ↔ C++ boundary has a small per-call overhead. For best performance, run heavy loops inside C++ (e.g., `update_grid()` once per frame) rather than calling a C++ setter thousands of times from GDScript.

---

## Compatibility & Platforms

* **Godot Version:** Tested and built for **Godot 4.4.1**.
* **Windows (x86_64):** Fully supported (Editor, Hot Reload, and Export).
* **Linux / macOS:** *planned.*

---

##  License

See LICENSE.md for the **AutoCpp** MIT License as well as third-party notices for **godot-cpp** and **Zig**.
