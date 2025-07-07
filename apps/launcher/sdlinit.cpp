#include <signal.h>

#include <SDL3/SDL.h>
#include <SDL3/SDL_main.h>

#include <components/debug/debugging.hpp>

bool initSDL()
{
    SDL_SetHint(SDL_HINT_RENDER_DRIVER, "software");
    SDL_SetMainReady();
    // Required for determining screen resolution and such on the Graphics tab
    if (SDL_Init(SDL_INIT_VIDEO) == false)
    {
        Log(Debug::Error) << "Could not initialize SDL! " + std::string(SDL_GetError());

        return false;
    }
    signal(SIGINT, SIG_DFL); // We don't want to use the SDL event loop in the launcher,
    // so reset SIGINT which SDL wants to redirect to an SDL_Quit event.

    return true;
}

void quitSDL()
{
    // Disconnect from SDL processes
    SDL_Quit();
}
