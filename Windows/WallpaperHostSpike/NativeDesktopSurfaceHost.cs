using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Threading;

namespace WallpaperHostSpike;

internal sealed class NativeDesktopSurfaceHost : IDisposable
{
    private const uint WsPopup = 0x80000000;
    private const uint WsExLayered = 0x00080000;
    private const uint WsExTransparent = 0x00000020;
    private const uint WsExToolWindow = 0x00000080;
    private const uint WsExNoActivate = 0x08000000;
    private const uint LwaAlpha = 0x00000002;
    private const uint SwpNoActivate = 0x0010;
    private const uint SwpFrameChanged = 0x0020;
    private const uint GwHwndNext = 2;
    private const uint GaParent = 1;
    private const uint WmPaint = 0x000F;
    private const uint WmEraseBkgnd = 0x0014;
    private const uint WmNcHitTest = 0x0084;
    private const uint WmHotkey = 0x0312;
    private const uint WmClose = 0x0010;
    private const uint HtTransparent = unchecked((uint)-1);
    private const uint DtLeft = 0x00000000;
    private const uint DtTop = 0x00000000;
    private const uint DtWordBreak = 0x00000010;
    private const uint TransparentBackgroundMode = 1;
    private const uint DibRgbColors = 0;
    private const uint SrcCopy = 0x00CC0020;
    private const uint ModAlt = 0x0001;
    private const uint VkF12 = 0x7B;
    private const int SwShownoActivate = 4;
    private const int SwHide = 0;
    private const int CloseHotkeyId = 0x5449;
    private const int ErrorClassAlreadyExists = 1410;
    private const string WindowClassName = "TotallyTilesWallpaperHostSpikeNative";
    private const string SurfaceText = "TotallyTiles Windows host spike\nBehind desktop icons\nAuto-close enabled\nAlt+F12 (hold Fn if required) closes now.";
    private const uint SurfaceColorRef = 0x00402B14;
    private const int OffscreenVerificationSize = 128;

    private static readonly WindowProcedureDelegate WindowProcedure = WindowProcedureCallback;
    private static readonly Dictionary<IntPtr, WpfSurfaceBitmap> SurfaceBitmaps = [];
    private static readonly Dictionary<IntPtr, SurfaceTransition> SurfaceTransitions = [];
    private static bool classRegistered;

    private sealed class SurfaceTransition(WpfSurfaceBitmap from, WpfSurfaceBitmap to)
    {
        public WpfSurfaceBitmap From { get; } = from;

        public WpfSurfaceBitmap To { get; } = to;

        public WpfSurfaceBitmap? Blended { get; set; }
    }

    private readonly DesktopHostTarget desktopHost;
    private readonly IReadOnlyList<DesktopRect> monitors;
    private readonly bool inspectionMode;
    private Func<int, int, WpfSurfaceBitmap>? bitmapRenderer;
    private readonly List<IntPtr> windows = [];
    private readonly HashSet<IntPtr> hotkeyWindows = [];

    public NativeDesktopSurfaceHost(
        DesktopHostTarget desktopHost,
        IReadOnlyList<DesktopRect> monitors,
        bool inspectionMode,
        Func<int, int, WpfSurfaceBitmap>? bitmapRenderer = null)
    {
        this.desktopHost = desktopHost;
        this.monitors = monitors;
        this.inspectionMode = inspectionMode;
        this.bitmapRenderer = bitmapRenderer;
    }

    public void Start()
    {
        RegisterWindowClass();
        if (inspectionMode)
        {
            var offscreenBounds = new DesktopRect(-10000, -10000, -9999, -9999);
            CreateSurface(offscreenBounds, show: false);
            return;
        }

        foreach (var monitor in monitors)
        {
            CreateSurface(monitor, show: true);
        }
    }

    public void BeginCrossfade(Func<int, int, WpfSurfaceBitmap> renderer)
    {
        ArgumentNullException.ThrowIfNull(renderer);
        if (windows.Count == 0)
        {
            throw new InvalidOperationException("The desktop surfaces have not been started.");
        }

        CompleteCrossfade();
        var replacements = new List<(IntPtr Window, WpfSurfaceBitmap Bitmap)>(windows.Count);
        try
        {
            foreach (var window in windows)
            {
                if (!SurfaceBitmaps.ContainsKey(window))
                {
                    throw new InvalidOperationException("A desktop surface has no bitmap to transition from.");
                }

                if (!GetClientRect(window, out var bounds))
                {
                    throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read the desktop surface size.");
                }

                var width = bounds.Right - bounds.Left;
                var height = bounds.Bottom - bounds.Top;
                if (width <= 0 || height <= 0)
                {
                    throw new InvalidOperationException("A desktop surface has invalid render dimensions.");
                }

                replacements.Add((window, renderer(width, height)));
            }
        }
        catch
        {
            foreach (var replacement in replacements)
            {
                replacement.Bitmap.Dispose();
            }

            throw;
        }

        foreach (var replacement in replacements)
        {
            SurfaceTransitions.Add(
                replacement.Window,
                new SurfaceTransition(SurfaceBitmaps[replacement.Window], replacement.Bitmap));
        }

        bitmapRenderer = renderer;
    }

    public void SetCrossfadeProgress(double progress)
    {
        if (!double.IsFinite(progress) || progress is < 0 or > 1)
        {
            throw new ArgumentOutOfRangeException(nameof(progress), "Crossfade progress must be between zero and one.");
        }

        if (SurfaceTransitions.Count == 0)
        {
            throw new InvalidOperationException("No desktop-surface crossfade is active.");
        }

        var newBlendedBitmaps = new Dictionary<IntPtr, WpfSurfaceBitmap>();
        if (progress < 1)
        {
            try
            {
                foreach (var window in windows)
                {
                    var transition = SurfaceTransitions[window];
                    if (transition.Blended is null)
                    {
                        newBlendedBitmaps.Add(
                            window,
                            new WpfSurfaceBitmap(
                                transition.From.Width,
                                transition.From.Height,
                                new byte[transition.From.Pixels.Length]));
                    }
                }
            }
            catch
            {
                foreach (var blended in newBlendedBitmaps.Values)
                {
                    blended.Dispose();
                }

                throw;
            }

            try
            {
                foreach (var window in windows)
                {
                    var transition = SurfaceTransitions[window];
                    var blended = transition.Blended ?? newBlendedBitmaps[window];
                    WpfSurfaceBitmap.BlendInto(
                        transition.From,
                        transition.To,
                        progress,
                        blended.Pixels);
                }
            }
            catch
            {
                foreach (var blended in newBlendedBitmaps.Values)
                {
                    blended.Dispose();
                }

                throw;
            }
        }

        foreach (var window in windows)
        {
            var transition = SurfaceTransitions[window];
            var previousBitmap = SurfaceBitmaps[window];
            if (progress >= 1)
            {
                SurfaceBitmaps[window] = transition.To;
                if (!ReferenceEquals(previousBitmap, transition.From) &&
                    !ReferenceEquals(previousBitmap, transition.To) &&
                    !ReferenceEquals(previousBitmap, transition.Blended))
                {
                    previousBitmap.Dispose();
                }

                transition.From.Dispose();
                transition.Blended?.Dispose();
            }
            else
            {
                if (transition.Blended is null)
                {
                    transition.Blended = newBlendedBitmaps[window];
                }

                SurfaceBitmaps[window] = transition.Blended
                    ?? throw new InvalidOperationException("The crossfade frame was not created.");
                if (!ReferenceEquals(previousBitmap, transition.From) &&
                    !ReferenceEquals(previousBitmap, transition.Blended))
                {
                    previousBitmap.Dispose();
                }
            }
        }

        if (progress >= 1)
        {
            SurfaceTransitions.Clear();
        }

        foreach (var window in windows)
        {
            if (!InvalidateRect(window, IntPtr.Zero, erase: false))
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not refresh a desktop surface.");
            }
        }
    }

    private void CompleteCrossfade()
    {
        foreach (var window in windows)
        {
            if (!SurfaceTransitions.TryGetValue(window, out var transition))
            {
                continue;
            }

            var currentBitmap = SurfaceBitmaps[window];
            SurfaceBitmaps[window] = transition.To;
            if (!ReferenceEquals(currentBitmap, transition.From) &&
                !ReferenceEquals(currentBitmap, transition.To) &&
                !ReferenceEquals(currentBitmap, transition.Blended))
            {
                currentBitmap.Dispose();
            }

            transition.From.Dispose();
            transition.Blended?.Dispose();

            if (!InvalidateRect(window, IntPtr.Zero, erase: false))
            {
                throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not complete a desktop-surface crossfade.");
            }
        }

        SurfaceTransitions.Clear();
    }

    public void StartOffscreenRenderVerification()
    {
        if (bitmapRenderer is null)
        {
            throw new InvalidOperationException("WPF bitmap rendering is not enabled for this host.");
        }

        RegisterWindowClass();
        var offscreenBounds = new DesktopRect(
            -10000,
            -10000,
            -10000 + OffscreenVerificationSize,
            -10000 + OffscreenVerificationSize);
        CreateSurface(
            offscreenBounds,
            show: true,
            renderer: bitmapRenderer,
            verifyWpfBitmap: true);
    }

    public void Dispose()
    {
        foreach (var window in windows)
        {
            var hasCurrentBitmap = SurfaceBitmaps.Remove(window, out var bitmap);
            if (hasCurrentBitmap)
            {
                bitmap?.Dispose();
            }

            if (SurfaceTransitions.Remove(window, out var transition))
            {
                if (!ReferenceEquals(bitmap, transition.From))
                {
                    transition.From.Dispose();
                }

                if (!ReferenceEquals(bitmap, transition.To))
                {
                    transition.To.Dispose();
                }

                if (!ReferenceEquals(bitmap, transition.Blended))
                {
                    transition.Blended?.Dispose();
                }
            }

            if (hotkeyWindows.Contains(window))
            {
                UnregisterHotKey(window, CloseHotkeyId);
            }

            if (IsWindow(window))
            {
                DestroyWindow(window);
            }
        }

        windows.Clear();
        hotkeyWindows.Clear();

        if (classRegistered)
        {
            UnregisterClass(WindowClassName, GetModuleHandle(null));
            classRegistered = false;
        }
    }

    private void RegisterWindowClass()
    {
        if (classRegistered)
        {
            return;
        }

        var instance = GetModuleHandle(null);
        var windowClass = new WindowClassEx
        {
            Size = (uint)Marshal.SizeOf<WindowClassEx>(),
            WindowProcedure = WindowProcedure,
            Instance = instance,
            ClassName = WindowClassName
        };

        if (RegisterClassEx(ref windowClass) == 0)
        {
            var error = Marshal.GetLastWin32Error();
            if (error != ErrorClassAlreadyExists)
            {
                throw new Win32Exception(error, "Could not register the native wallpaper test window.");
            }
        }

        classRegistered = true;
    }

    private void CreateSurface(
        DesktopRect bounds,
        bool show,
        Func<int, int, WpfSurfaceBitmap>? renderer = null,
        bool verifyWpfBitmap = false)
    {
        var instance = GetModuleHandle(null);
        var window = CreateWindowEx(
            WsExLayered | WsExTransparent | WsExToolWindow | WsExNoActivate,
            WindowClassName,
            "TotallyTiles Windows host spike",
            WsPopup,
            0,
            0,
            0,
            0,
            IntPtr.Zero,
            IntPtr.Zero,
            instance,
            IntPtr.Zero);
        if (window == IntPtr.Zero)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not create the native test surface.");
        }

        windows.Add(window);
        var activeRenderer = renderer ?? bitmapRenderer;
        if (activeRenderer is not null)
        {
            SurfaceBitmaps.Add(window, activeRenderer(bounds.Width, bounds.Height));
        }

        if (!SetLayeredWindowAttributes(window, 0, 255, LwaAlpha))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not configure the test surface.");
        }

        SetLastErrorNative(0);
        var previousParent = SetParent(window, desktopHost.ParentWindow);
        var setParentError = Marshal.GetLastWin32Error();
        var actualParent = GetAncestor(window, GaParent);
        if (actualParent != desktopHost.ParentWindow)
        {
            var message =
                $"Native SetParent returned {previousParent}; expected {desktopHost.ParentWindow}, got {actualParent}.";
            if (setParentError != 0)
            {
                throw new Win32Exception(setParentError, message);
            }

            throw new InvalidOperationException(message);
        }

        var insertAfter = desktopHost.Kind == DesktopHostKind.ProgramManager
            ? desktopHost.ShellView
            : IntPtr.Zero;
        var flags = SwpNoActivate | SwpFrameChanged;
        if (!SetWindowPos(
                window,
                insertAfter,
                bounds.Left - desktopHost.Bounds.Left,
                bounds.Top - desktopHost.Bounds.Top,
                bounds.Width,
                bounds.Height,
                flags))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not position the native test surface.");
        }

        if (desktopHost.Kind == DesktopHostKind.ProgramManager &&
            !IsAfterShellView(window, desktopHost.ShellView))
        {
            throw new InvalidOperationException("The native test surface was not ordered behind desktop icons.");
        }

        var registeredHotkey = RegisterHotKey(window, CloseHotkeyId, ModAlt, VkF12);
        if (registeredHotkey)
        {
            hotkeyWindows.Add(window);
        }

        if (show)
        {
            ShowWindow(window, SwShownoActivate);
            if (desktopHost.Kind == DesktopHostKind.ProgramManager &&
                !IsAfterShellView(window, desktopHost.ShellView))
            {
                ShowWindow(window, 0);
                throw new InvalidOperationException("The test surface moved above desktop icons after showing.");
            }

            if (verifyWpfBitmap)
            {
                VerifyWpfBitmapBlit(window);
                ShowWindow(window, SwHide);
            }
        }
        else
        {
            var report = string.Join(
                Environment.NewLine,
                $"Host path: {desktopHost.Kind}",
                $"Expected parent: {desktopHost.ParentWindow}",
                $"Actual parent: {actualParent}",
                $"Shell view: {desktopHost.ShellView}",
                $"Follows shell view in z-order: {IsAfterShellView(window, desktopHost.ShellView)}",
                $"Host bounds: {desktopHost.Bounds}",
                $"Surface bounds: {GetWindowBounds(window)}");
            File.WriteAllText(
                Path.Combine(Path.GetTempPath(), "TotallyTilesWallpaperHostSpike-inspection.txt"),
                report);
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

    private static IntPtr WindowProcedureCallback(IntPtr window, uint message, IntPtr wParam, IntPtr lParam)
    {
        switch (message)
        {
            case WmEraseBkgnd:
                PaintBackground(window, wParam);
                return new IntPtr(1);
            case WmPaint:
                PaintSurface(window);
                return IntPtr.Zero;
            case WmNcHitTest:
                return new IntPtr(unchecked((int)HtTransparent));
            case WmHotkey:
                Application.Current.Dispatcher.BeginInvoke(
                    DispatcherPriority.Send,
                    new Action(() => Application.Current.Shutdown()));
                return IntPtr.Zero;
            case WmClose:
                DestroyWindow(window);
                return IntPtr.Zero;
            default:
                return DefWindowProc(window, message, wParam, lParam);
        }
    }

    private static void PaintSurface(IntPtr window)
    {
        var paint = new PaintStruct { Reserved = new byte[32] };
        var deviceContext = BeginPaint(window, ref paint);
        if (SurfaceBitmaps.TryGetValue(window, out var bitmap))
        {
            GetClientRect(window, out var rect);
            var bitmapInfo = bitmap.BitmapInfo;
            bitmap.LastBlitResult = StretchDIBits(
                deviceContext,
                0,
                0,
                rect.Right - rect.Left,
                rect.Bottom - rect.Top,
                0,
                0,
                bitmap.Width,
                bitmap.Height,
                bitmap.PixelAddress,
                ref bitmapInfo,
                DibRgbColors,
                SrcCopy);
        }
        else
        {
            PaintBackground(window, deviceContext);
            GetClientRect(window, out var rect);
            rect.Left += 32;
            rect.Top += 32;
            SetBkMode(deviceContext, TransparentBackgroundMode);
            SetTextColor(deviceContext, 0x00FFFFFF);
            DrawText(deviceContext, SurfaceText, -1, ref rect, DtLeft | DtTop | DtWordBreak);
        }

        EndPaint(window, ref paint);
    }

    private static void VerifyWpfBitmapBlit(IntPtr window)
    {
        if (!SurfaceBitmaps.TryGetValue(window, out var bitmap))
        {
            throw new InvalidOperationException("No WPF-rendered bitmap was assigned to the verification surface.");
        }

        InvalidateRect(window, IntPtr.Zero, erase: true);
        if (!UpdateWindow(window))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not paint the off-screen verification surface.");
        }

        var deviceContext = GetDC(window);
        if (deviceContext == IntPtr.Zero)
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read the off-screen surface pixels.");
        }

        uint pixel;
        try
        {
            pixel = GetPixel(deviceContext, bitmap.Width - 1, bitmap.Height - 1);
        }
        finally
        {
            ReleaseDC(window, deviceContext);
        }

        if (bitmap.LastBlitResult <= 0 || pixel != WpfBitmapRenderer.BackgroundColorRef)
        {
            throw new InvalidOperationException(
                $"WPF-to-GDI render verification failed: blit result {bitmap.LastBlitResult}, " +
                $"pixel 0x{pixel:X8}, expected 0x{WpfBitmapRenderer.BackgroundColorRef:X8}.");
        }

        File.WriteAllText(
            Path.Combine(Path.GetTempPath(), "TotallyTilesWallpaperHostSpike-render-validation.txt"),
            $"Blit scanlines: {bitmap.LastBlitResult}{Environment.NewLine}Pixel COLORREF: 0x{pixel:X8}{Environment.NewLine}");
    }

    private static void PaintBackground(IntPtr window, IntPtr deviceContext)
    {
        var brush = CreateSolidBrush(SurfaceColorRef);
        if (brush == IntPtr.Zero)
        {
            return;
        }

        var rect = new NativeRect();
        if (GetClientRect(window, out rect))
        {
            FillRect(deviceContext, ref rect, brush);
        }

        DeleteObject(brush);
    }

    private static DesktopRect GetWindowBounds(IntPtr window)
    {
        if (!GetWindowRect(window, out var rect))
        {
            throw new Win32Exception(Marshal.GetLastWin32Error(), "Could not read the native surface bounds.");
        }

        return new DesktopRect(rect.Left, rect.Top, rect.Right, rect.Bottom);
    }

    private delegate IntPtr WindowProcedureDelegate(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WindowClassEx
    {
        public uint Size;
        public uint Style;
        public WindowProcedureDelegate WindowProcedure;
        public int ClassExtra;
        public int WindowExtra;
        public IntPtr Instance;
        public IntPtr Icon;
        public IntPtr Cursor;
        public IntPtr BackgroundBrush;
        public string? MenuName;
        public string ClassName;
        public IntPtr SmallIcon;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct NativeRect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PaintStruct
    {
        public IntPtr DeviceContext;
        [MarshalAs(UnmanagedType.Bool)]
        public bool Erase;
        public NativeRect PaintRect;
        [MarshalAs(UnmanagedType.Bool)]
        public bool Restore;
        [MarshalAs(UnmanagedType.Bool)]
        public bool IncrementalUpdate;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 32)]
        public byte[] Reserved;
    }

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
    private static extern IntPtr GetModuleHandle(string? moduleName);

    [DllImport("kernel32.dll", EntryPoint = "SetLastError")]
    private static extern void SetLastErrorNative(uint errorCode);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern ushort RegisterClassEx(ref WindowClassEx windowClass);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool UnregisterClass(string className, IntPtr instance);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateWindowEx(
        uint extendedStyle,
        string className,
        string windowName,
        uint style,
        int x,
        int y,
        int width,
        int height,
        IntPtr parent,
        IntPtr menu,
        IntPtr instance,
        IntPtr parameter);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr SetParent(IntPtr child, IntPtr parent);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetAncestor(IntPtr window, uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetLayeredWindowAttributes(IntPtr window, uint colorKey, byte alpha, uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(
        IntPtr window,
        IntPtr insertAfter,
        int x,
        int y,
        int width,
        int height,
        uint flags);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool ShowWindow(IntPtr window, int command);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyWindow(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool IsWindow(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetWindow(IntPtr window, uint command);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetWindowRect(IntPtr window, out NativeRect rect);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetClientRect(IntPtr window, out NativeRect rect);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool InvalidateRect(IntPtr window, IntPtr rect, [MarshalAs(UnmanagedType.Bool)] bool erase);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UpdateWindow(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr GetDC(IntPtr window);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern int ReleaseDC(IntPtr window, IntPtr deviceContext);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern uint GetPixel(IntPtr deviceContext, int x, int y);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool UnregisterHotKey(IntPtr window, int id);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr DefWindowProc(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern IntPtr BeginPaint(IntPtr window, ref PaintStruct paint);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool EndPaint(IntPtr window, ref PaintStruct paint);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern int FillRect(IntPtr deviceContext, ref NativeRect rect, IntPtr brush);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern IntPtr CreateSolidBrush(uint color);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern bool DeleteObject(IntPtr handle);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern int StretchDIBits(
        IntPtr deviceContext,
        int destinationX,
        int destinationY,
        int destinationWidth,
        int destinationHeight,
        int sourceX,
        int sourceY,
        int sourceWidth,
        int sourceHeight,
        IntPtr bits,
        ref NativeBitmapInfo bitmapInfo,
        uint colorUse,
        uint rasterOperation);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern int SetBkMode(IntPtr deviceContext, uint mode);

    [DllImport("gdi32.dll", SetLastError = true)]
    private static extern uint SetTextColor(IntPtr deviceContext, uint color);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern int DrawText(IntPtr deviceContext, string text, int length, ref NativeRect rect, uint format);

}
