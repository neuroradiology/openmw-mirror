#include "sdlvideowrapper.hpp"

#include <components/debug/debuglog.hpp>
#include <components/sdlutil/sdlgraphicswindow.hpp>
#include <components/settings/settings.hpp>
#include <components/settings/values.hpp>

#include <osgViewer/Viewer>

#include <SDL3/SDL_video.h>

namespace SDLUtil
{
    VideoWrapper::VideoWrapper(SDL_Window* window, osg::ref_ptr<osgViewer::Viewer> viewer)
        : mWindow(window)
        , mViewer(std::move(viewer))
        , mGamma(1.f)
        , mContrast(1.f)
        , mHasSetGammaContrast(false)
    {
        // FIXME: unsupported in SDL3
        // SDL_GetWindowGammaRamp(mWindow, mOldSystemGammaRamp, &mOldSystemGammaRamp[256], &mOldSystemGammaRamp[512]);
    }

    VideoWrapper::~VideoWrapper()
    {
        SDL_SetWindowFullscreen(mWindow, false);
        SDL_SyncWindow(mWindow);

        // If user hasn't touched the defaults no need to restore
        // FIXME: unsupported in SDL3
        // if (mHasSetGammaContrast)
        //    SDL_SetWindowGammaRamp(mWindow, mOldSystemGammaRamp, &mOldSystemGammaRamp[256],
        //    &mOldSystemGammaRamp[512]);
    }

    void VideoWrapper::setSyncToVBlank(VSyncMode vsyncMode)
    {
        osgViewer::Viewer::Windows windows;
        mViewer->getWindows(windows);
        mViewer->stopThreading();
        for (osgViewer::Viewer::Windows::iterator it = windows.begin(); it != windows.end(); ++it)
        {
            osgViewer::GraphicsWindow* win = *it;
            if (GraphicsWindowSDL3* sdl3win = dynamic_cast<GraphicsWindowSDL3*>(win))
                sdl3win->setSyncToVBlank(vsyncMode);
            else
                win->setSyncToVBlank(vsyncMode != VSyncMode::Disabled);
        }
        mViewer->startThreading();
    }

    void VideoWrapper::setGammaContrast(float gamma, float contrast)
    {
        if (gamma == mGamma && contrast == mContrast)
            return;

        mGamma = gamma;
        mContrast = contrast;

        mHasSetGammaContrast = true;

        Uint16 red[256], green[256], blue[256];
        for (int i = 0; i < 256; i++)
        {
            float k = i / 256.0f;
            k = (k - 0.5f) * contrast + 0.5f;
            k = pow(k, 1.f / gamma);
            k *= 256;
            float value = k * 256;
            if (value > 65535)
                value = 65535;
            else if (value < 0)
                value = 0;

            red[i] = green[i] = blue[i] = static_cast<Uint16>(value);
        }
        // FIXME: unsupported in SDL3
        // if (SDL_SetWindowGammaRamp(mWindow, red, green, blue) < 0)
        //    Log(Debug::Warning) << "Couldn't set gamma: " << SDL_GetError();
    }

    void VideoWrapper::setVideoMode(int width, int height, Settings::WindowMode windowMode, bool windowBorder)
    {
        SDL_SetWindowFullscreen(mWindow, false);

        if (SDL_GetWindowFlags(mWindow) & SDL_WINDOW_MAXIMIZED)
        {
            SDL_RestoreWindow(mWindow);
            SDL_SyncWindow(mWindow);
        }

        int w, h;
        SDL_GetWindowSize(mWindow, &w, &h);
        int dw, dh;
        SDL_GetWindowSizeInPixels(mWindow, &dw, &dh);

        if (windowMode == Settings::WindowMode::Fullscreen || windowMode == Settings::WindowMode::WindowedFullscreen)
        {
            SDL_SetWindowSize(mWindow, width / (dw / w), height / (dh / h));
            SDL_SetWindowFullscreen(mWindow, true);
            SDL_SyncWindow(mWindow);

            if (windowMode == Settings::WindowMode::Fullscreen)
            {
                int screen = Settings::video().mScreen + 1;

                SetExclusiveFullscreenMode(mWindow, screen, width, height);
            }
        }
        else
        {
            SDL_SetWindowSize(mWindow, width / (dw / w), height / (dh / h));
            SDL_SetWindowBordered(mWindow, windowBorder ? true : false);
            SDL_SyncWindow(mWindow);

            centerWindow();
        }

        SDL_SyncWindow(mWindow);
    }

    void VideoWrapper::centerWindow()
    {
        // Resize breaks the sdl window in some cases; see issue: #5539
        SDL_Rect rect{};
        int x = 0;
        int y = 0;
        int w = 0;
        int h = 0;
        auto index = SDL_GetDisplayForWindow(mWindow);
        SDL_GetDisplayBounds(index, &rect);
        SDL_GetWindowSize(mWindow, &w, &h);

        x = rect.x;
        y = rect.y;

        // Center dimensions that do not fill the screen
        if (w < rect.w)
        {
            x = rect.x + rect.w / 2 - w / 2;
        }
        if (h < rect.h)
        {
            y = rect.y + rect.h / 2 - h / 2;
        }

        SDL_SetWindowPosition(mWindow, x, y);
    }

    void SetExclusiveFullscreenMode(SDL_Window* window, int screen, int width, int height)
    {
        const SDL_DisplayMode* current = SDL_GetCurrentDisplayMode(screen);
        int modesCount;
        auto** modes = SDL_GetFullscreenDisplayModes(screen, &modesCount);
        if (modes == nullptr)
        {
            Log(Debug::Error) << "Failed to get number of display modes: " << SDL_GetError();
        }
        else
        {
            for (int i = 0; i < modesCount; i++)
            {
                auto* mode = modes[i];

                if (mode->w != width)
                    continue;

                if (mode->h != height)
                    continue;

                if (abs(mode->refresh_rate - current->refresh_rate) > 1)
                    continue;

                if (mode->pixel_density != current->pixel_density)
                    continue;

                if (mode->format != current->format)
                    continue;

                SDL_SetWindowFullscreenMode(window, mode);
                SDL_SyncWindow(window);
                SDL_free(modes);
                return;
            }

            Log(Debug::Error) << "Failed to find a suitable exclusive fullscreen mode, using borderless fullscreen "
                                 "mode as a fallback.";
        }
    }
}
