#ifndef OPENMW_COMPONENTS_GLTFOSG_LOADER
#define OPENMW_COMPONENTS_GLTFOSG_LOADER

#include <string>
#include <osg/ref_ptr>
#include <components/vfs/pathutil.hpp>
#include <osg/Group>
#include <osg/NodeVisitor>
#include <tiny_gltf.h>

namespace osg
{
    class Node;
}

namespace Resource
{
    class ImageManager;
    class BgsmFileManager;
}

namespace GltfOsg
{
    /// The main class responsible for loading glTF files into an OSG-Scenegraph.
    /// @par This scene graph is self-contained and can be cloned using osg::clone if desired.
    class Loader
    {
    public:
        /// Create a scene graph for the given glTF file.
        /// Auto-detects when skinning is used and wraps the graph in a Skeleton if so.
        static osg::ref_ptr<osg::Node> load(
            const std::string& filename, Resource::ImageManager* imageManager, Resource::BgsmFileManager* materialManager);
        static osg::ref_ptr<osg::Node> load(
            const tinygltf::Model& model, Resource::ImageManager* imageManager, Resource::BgsmFileManager* materialManager = nullptr);

        /// Set whether or not nodes marked as "MRK" should be shown.
        /// These should be hidden ingame, but visible in the editor.
        /// Default: false.
        static void setShowMarkers(bool show);
        static bool getShowMarkers();

        /// Set the mask to use for hidden nodes. The default is 0, i.e. updates to those nodes can no longer happen.
        /// If you need to run animations or physics for hidden nodes, you may want to set this to a non-zero mask and
        /// remove exactly that mask from the camera's cull mask.
        static void setHiddenNodeMask(unsigned int mask);
        static unsigned int getHiddenNodeMask();
    };
}

#endif 