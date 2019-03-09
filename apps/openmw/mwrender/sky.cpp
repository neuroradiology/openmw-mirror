#include "skymanagerdefault.hpp"

namespace MWRender
{

std::unique_ptr<SkyManager> createSkyManager(osg::Group* parentNode, Resource::SceneManager* sceneMgr)
{
    return std::unique_ptr<SkyManager>(new SkyManagerDefault(parentNode, sceneMgr));
}


}
