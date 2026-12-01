using System.ComponentModel;
using System.Runtime.InteropServices;

namespace WallpaperHostSpike;

internal readonly record struct DesktopRect(int Left, int Top, int Right, int Bottom)
{
    public int Width => Right - Left;
    public int Height => Bottom - Top;
}

internal enum DesktopHostKind
{
    WorkerWindow,
    ProgramManager
}

internal readonly record struct DesktopHostTarget(
    IntPtr ParentWindow,
    IntPtr ShellView,
    DesktopRect Bounds,
    DesktopHostKind Kind);

internal static class DesktopSurfaceHost
{
    private const uint WorkerWindowMessage = 0x052C;
    private const uint SendMessageTimeoutFlags = 0x0002;
    private const int GwlStyle = -16;
    private const int GwlExStyle = -20;
    private const long WsChild = 0x40000000L;
    private const long WsPopup = unchecked((int)0x80000000);
    private const long WsVisible = 0x10000000L;
    private const long WsOverlappedWindow = 0x00CF0000L;
    private const long WsExTransparent = 0x00000020L;
    private const long WsExToolWindow = 0x00000080L;
    private const long WsExNoActivate = 0x08000000L;
    private const uint SwpNoActivate = 0x0010;
    private const uint SwpFrameChanged = 0x0020;
    private const uint SwpShowWindow = 0x0040;
    private const uint SwpNoMove = 0x0002;
    private const uint SwpNoSize = 0x0001;
    private const uint GwHwndNext = 2;
    private const uint ModAlt = 0x0001;
    private const uint VkF12 = 0x7B;

    public const int WindowHotkeyMessage = 0x0312;
    public const int CloseHotkeyId = 0x5449;

    public static DesktopHostTarget DiscoverDesktopHost()
    {
        var programManager = FindWindow("Progman", null);
        if (programManager == IntPtr.Zero)
        {
            throw new InvalidOperationException("The Windows desktop host (Progman) was not found.");
        }

        SendMessageTimeout(
            programManager,
            WorkerWindowMessage,
            IntPtr.Zero,
            IntPtr.Zero,
            SendMessageTimeoutFlags,
            1000,
            out _);

        var shellView = FindWindowEx(programManager, IntPtr.Zero, "SHELLDLL_DefView", null);
        if (shellView == IntPtr.Zero)
        {
            throw new InvalidOperationException("Explorer did not expose its desktop icon view.");
        }

        var workerWindow = FindWindowEx(IntPtr.Zero, programManager, "WorkerW", null);

        var kind = workerWindow == IntPtr.Zero ? DesktopHostKind.ProgramManager : DesktopHostKind.WorkerWindow;
        var parent = workerWindow == IntPtr.Zero ? programManager : workerWindow;
        return new DesktopHostTarget(parent, shellView, GetWindowBounds(parent), kind);
    }

    public static DesktopRect GetWindowBounds(IntPtr window)
    {
        if (!GetWindowRect(window, out var rect))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read the desktop surface bounds.");
        }

        return new DesktopRect(rect.Left, rect.Top, rect.Right, rect.Bottom);
    }

    public static IReadOnlyList<DesktopRect> GetMonitorBounds()
    {
        var monitors = new List<DesktopRect>();
        Win32Exception? enumerationError = null;
        var succeeded = EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, _, _, _) =>
        {
            var info = new MonitorInfo { Size = (uint)Marshal.SizeOf<MonitorInfo>() };
            if (!GetMonitorInfo(monitor, ref info))
            {
                enumerationError = new Win32Exception(Marshal.GetLastWin32Error(), "Could not read monitor bounds.");
                return false;
            }

            monitors.Add(new DesktopRect(
                info.Monitor.Left,
                info.Monitor.Top,
                info.Monitor.Right,
                info.Monitor.Bottom));
            return true;
        }, IntPtr.Zero);

        if (enumerationError is not null)
        {
            throw enumerationError;
        }

        if (!succeeded)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not enumerate active monitors.");
        }

        return monitors;
    }

    public static void AttachToDesktopHost(
        IntPtr surfaceWindow,
        DesktopHostTarget desktopHost,
        DesktopRect monitorBounds)
    {
        var style = GetWindowLongPtr(surfaceWindow, GwlStyle).ToInt64();
        style &= ~WsPopup;
        style &= ~WsOverlappedWindow;
        style |= WsChild | WsVisible;
        SetWindowLongPtr(surfaceWindow, GwlStyle, new IntPtr(style));

        var extendedStyle = GetWindowLongPtr(surfaceWindow, GwlExStyle).ToInt64();
        extendedStyle |= WsExTransparent | WsExNoActivate | WsExToolWindow;
        SetWindowLongPtr(surfaceWindow, GwlExStyle, new IntPtr(extendedStyle));

        if (!SetWindowPos(
                surfaceWindow,
                IntPtr.Zero,
                0,
                0,
                0,
                0,
                SwpNoActivate | SwpFrameChanged | SwpNoMove | SwpNoSize))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not apply child-window styles.");
        }

        SetLastErrorNative(0);
        var previousParent = SetParent(surfaceWindow, desktopHost.ParentWindow);
        var setParentError = Marshal.GetLastWin32Error();
        var actualParent = GetParent(surfaceWindow);
        if (actualParent != desktopHost.ParentWindow)
        {
            var message = $"SetParent returned {previousParent}; expected parent {desktopHost.ParentWindow}, actual parent {actualParent}.";
            if (setParentError != 0)
            {
                throw new Win32Exception(setParentError, message);
            }

            throw new InvalidOperationException(message);
        }

        PositionInDesktopHost(surfaceWindow, desktopHost, monitorBounds);
    }

    public static string DescribeWindow(
        IntPtr surfaceWindow,
        DesktopHostTarget desktopHost,
        DesktopRect surfaceBounds)
    {
        var style = GetWindowLongPtr(surfaceWindow, GwlStyle).ToInt64();
        var actualParent = GetParent(surfaceWindow);
        var root = GetAncestor(surfaceWindow, 2);
        var actualBounds = GetWindowBounds(surfaceWindow);
        var followsShellView = IsAfterShellView(surfaceWindow, desktopHost.ShellView);
        return string.Join(
            Environment.NewLine,
            $"Handle: {surfaceWindow}",
            $"Host path: {desktopHost.Kind}",
            $"Expected parent: {desktopHost.ParentWindow}",
            $"Actual parent: {actualParent}",
            $"Root ancestor: {root}",
            $"Child style: {(style & WsChild) != 0}",
            $"Shell view: {desktopHost.ShellView}",
            $"Follows shell view in z-order: {followsShellView}",
            $"Host bounds: {desktopHost.Bounds}",
            $"Surface bounds: {surfaceBounds}",
            $"Actual bounds: {actualBounds}");
    }

    public static void PositionInDesktopHost(
        IntPtr surfaceWindow,
        DesktopHostTarget desktopHost,
        DesktopRect monitorBounds)
    {
        var x = monitorBounds.Left - desktopHost.Bounds.Left;
        var y = monitorBounds.Top - desktopHost.Bounds.Top;
        var insertAfter = desktopHost.Kind == DesktopHostKind.ProgramManager
            ? desktopHost.ShellView
            : IntPtr.Zero;
        if (!SetWindowPos(
                surfaceWindow,
                insertAfter,
                x,
                y,
                monitorBounds.Width,
                monitorBounds.Height,
                SwpNoActivate | SwpFrameChanged | SwpShowWindow))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not position the test surface.");
        }

        if (desktopHost.Kind == DesktopHostKind.ProgramManager &&
            !IsAfterShellView(surfaceWindow, desktopHost.ShellView))
        {
            throw new InvalidOperationException("Explorer did not keep the surface behind the desktop icon view.");
        }
    }

    private static bool IsAfterShellView(IntPtr surfaceWindow, IntPtr shellView)
    {
        var current = GetWindow(shellView, GwHwndNext);
        for (var index = 0; current != IntPtr.Zero && index < 64; index++)
        {
            if (current == surfaceWindow)
            {
                return true;
            }

            current = GetWindow(current, GwHwndNext);
        }

        return false;
    }

    public static bool RegisterCloseHotkey(IntPtr window) =>
        RegisterHotKey(window, CloseHotkeyId, ModAlt, VkF12);

    public static void UnregisterCloseHotkey(IntPtr window) =>
        UnregisterHotKey(window, CloseHotkeyId);

    private static IntPtr GetWindowLongPtr(IntPtr window, int index) =>
        IntPtr.Size == 8
            ? GetWindowLongPtr64(window, index)
            : new IntPtr(GetWindowLong32(window, index));

    private static IntPtr SetWindowLongPtr(IntPtr window, int index, IntPtr value) =>
        IntPtr.Size == 8
            ? SetWindowLongPtr64(window, index, value)
            : new IntPtr(SetWindowLong32(window, index, value.ToInt32()));

    private delegate bool MonitorEnumCallback(IntPtr monitor, IntPtr deviceContext, IntPtr rect, IntPtr parameter);

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MonitorInfo
    {
        public uint Size;
        public NativeRect Monitor;
        public NativeRect Work;
        public uint Flags;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr FindWindow(string className, string? windowName);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr childAfter, string className, string? windowName);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SendMessageTimeout(
        IntPtr window,
        uint message,
        IntPtr wParam,
        IntPtr lParam,
        uint flags,
        uint timeout,
        out IntPtr result);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetWindowRect(IntPtr window, out NativeRect rect);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool EnumDisplayMonitors(
        IntPtr deviceContext,
        IntPtr clip,
        MonitorEnumCallback callback,
        IntPtr parameter);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetMonitorInfo(IntPtr monitor, ref MonitorInfo info);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW", SetLastError = true)]
    private static extern IntPtr GetWindowLongPtr64(IntPtr window, int index);

    [DllImport("user32.dll", EntryPoint = "GetWindowLongW", SetLastError = true)]
    private static extern int GetWindowLong32(IntPtr window, int index);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW", SetLastError = true)]
    private static extern IntPtr SetWindowLongPtr64(IntPtr window, int index, IntPtr value);

    [DllImport("user32.dll", EntryPoint = "SetWindowLongW", SetLastError = true)]
    private static extern int SetWindowLong32(IntPtr window, int index, int value);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetParent(IntPtr child, IntPtr parent);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetParent(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetAncestor(IntPtr window, uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetWindow(IntPtr window, uint command);

    [DllImport("kernel32.dll", EntryPoint = "SetLastError")]
    private static extern void SetLastErrorNative(uint errorCode);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SetWindowPos(
        IntPtr window,
        IntPtr insertAfter,
        int x,
        int y,
        int width,
        int height,
        uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);

    [DllImport("user32.dll", SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UnregisterHotKey(IntPtr window, int id);
}
