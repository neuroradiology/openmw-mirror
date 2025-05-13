#include "loader.hpp"

#include <osg/Geometry>
#include <osg/Group>
#include <osg/Image>
#include <osg/Material>
#include <osg/MatrixTransform>
#include <osg/Node>
#include <osg/StateSet>
#include <osg/Texture2D>

#include <components/debug/debuglog.hpp>
#include <components/resource/bgsmfilemanager.hpp>
#include <components/resource/imagemanager.hpp>
#include <components/sceneutil/riggeometry.hpp>
#include <components/sceneutil/skeleton.hpp>
#include <components/vfs/pathutil.hpp>

#include <tiny_gltf.h>

namespace GltfOsg
{
    namespace
    {
        bool sShowMarkers = false;
        unsigned int sHiddenNodeMask = 0;

        osg::ref_ptr<osg::Node> createNodeFromGltfNode(
            const tinygltf::Model& model, const tinygltf::Node& node, Resource::ImageManager* imageManager)
        {
            osg::ref_ptr<osg::Group> group = new osg::Group;

            // Set node name
            if (!node.name.empty())
                group->setName(node.name);

            // Set node transform
            if (!node.matrix.empty())
            {
                osg::Matrixf matrix;
                for (int i = 0; i < 16; ++i)
                    matrix.ptr()[i] = static_cast<float>(node.matrix[i]);
                osg::ref_ptr<osg::MatrixTransform> transform = new osg::MatrixTransform(matrix);
                transform->addChild(group);
                group = transform;
            }
            else
            {
                if (!node.translation.empty())
                {
                    osg::Matrixf matrix;
                    matrix.makeTranslate(static_cast<float>(node.translation[0]),
                        static_cast<float>(node.translation[1]), static_cast<float>(node.translation[2]));
                    osg::ref_ptr<osg::MatrixTransform> transform = new osg::MatrixTransform(matrix);
                    transform->addChild(group);
                    group = transform;
                }

                if (!node.rotation.empty())
                {
                    osg::Matrixf matrix;
                    matrix.makeRotate(static_cast<float>(node.rotation[3]), static_cast<float>(node.rotation[0]),
                        static_cast<float>(node.rotation[1]), static_cast<float>(node.rotation[2]));
                    osg::ref_ptr<osg::MatrixTransform> transform = new osg::MatrixTransform(matrix);
                    transform->addChild(group);
                    group = transform;
                }

                if (!node.scale.empty())
                {
                    osg::Matrixf matrix;
                    matrix.makeScale(static_cast<float>(node.scale[0]), static_cast<float>(node.scale[1]),
                        static_cast<float>(node.scale[2]));
                    osg::ref_ptr<osg::MatrixTransform> transform = new osg::MatrixTransform(matrix);
                    transform->addChild(group);
                    group = transform;
                }
            }

            // Add mesh if present
            if (node.mesh >= 0)
            {
                const tinygltf::Mesh& mesh = model.meshes[node.mesh];
                for (const auto& primitive : mesh.primitives)
                {
                    if (primitive.indices < 0)
                        continue; // Skip primitives without indices

                    osg::ref_ptr<osg::Geometry> geometry = new osg::Geometry;
                    osg::ref_ptr<osg::Vec3Array> vertices = new osg::Vec3Array;
                    osg::ref_ptr<osg::Vec3Array> normals = new osg::Vec3Array;
                    osg::ref_ptr<osg::Vec2Array> texcoords = new osg::Vec2Array;

                    // Get vertex positions
                    const tinygltf::Accessor& posAccessor = model.accessors[primitive.attributes.at("POSITION")];
                    const tinygltf::BufferView& posView = model.bufferViews[posAccessor.bufferView];
                    const tinygltf::Buffer& posBuffer = model.buffers[posView.buffer];
                    const float* posData
                        = reinterpret_cast<const float*>(&posBuffer.data[posView.byteOffset + posAccessor.byteOffset]);

                    // Get vertex normals if present
                    const float* normalData = nullptr;
                    if (primitive.attributes.find("NORMAL") != primitive.attributes.end())
                    {
                        const tinygltf::Accessor& normalAccessor = model.accessors[primitive.attributes.at("NORMAL")];
                        const tinygltf::BufferView& normalView = model.bufferViews[normalAccessor.bufferView];
                        const tinygltf::Buffer& normalBuffer = model.buffers[normalView.buffer];
                        normalData = reinterpret_cast<const float*>(
                            &normalBuffer.data[normalView.byteOffset + normalAccessor.byteOffset]);
                    }

                    // Get texture coordinates if present
                    const float* texcoordData = nullptr;
                    if (primitive.attributes.find("TEXCOORD_0") != primitive.attributes.end())
                    {
                        const tinygltf::Accessor& texcoordAccessor
                            = model.accessors[primitive.attributes.at("TEXCOORD_0")];
                        const tinygltf::BufferView& texcoordView = model.bufferViews[texcoordAccessor.bufferView];
                        const tinygltf::Buffer& texcoordBuffer = model.buffers[texcoordView.buffer];
                        texcoordData = reinterpret_cast<const float*>(
                            &texcoordBuffer.data[texcoordView.byteOffset + texcoordAccessor.byteOffset]);
                    }

                    // Get indices
                    const tinygltf::Accessor& indexAccessor = model.accessors[primitive.indices];
                    const tinygltf::BufferView& indexView = model.bufferViews[indexAccessor.bufferView];
                    const tinygltf::Buffer& indexBuffer = model.buffers[indexView.buffer];
                    const unsigned short* indexData = reinterpret_cast<const unsigned short*>(
                        &indexBuffer.data[indexView.byteOffset + indexAccessor.byteOffset]);

                    // Fill vertex data
                    for (size_t i = 0; i < posAccessor.count; ++i)
                    {
                        vertices->push_back(osg::Vec3f(posData[i * 3], posData[i * 3 + 1], posData[i * 3 + 2]));
                        if (normalData)
                            normals->push_back(
                                osg::Vec3f(normalData[i * 3], normalData[i * 3 + 1], normalData[i * 3 + 2]));
                        if (texcoordData)
                            texcoords->push_back(osg::Vec2f(texcoordData[i * 2], texcoordData[i * 2 + 1]));
                    }

                    // Set vertex data
                    geometry->setVertexArray(vertices);
                    if (!normals->empty())
                        geometry->setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
                    if (!texcoords->empty())
                        geometry->setTexCoordArray(0, texcoords);

                    // Set indices
                    osg::ref_ptr<osg::DrawElementsUShort> indices
                        = new osg::DrawElementsUShort(osg::PrimitiveSet::TRIANGLES);
                    for (size_t i = 0; i < indexAccessor.count; ++i)
                        indices->push_back(indexData[i]);
                    geometry->addPrimitiveSet(indices);

                    // Add material if present
                    if (primitive.material >= 0)
                    {
                        const tinygltf::Material& material = model.materials[primitive.material];
                        osg::ref_ptr<osg::StateSet> stateSet = new osg::StateSet;

                        // Set base color
                        if (material.pbrMetallicRoughness.baseColorFactor.size() == 4)
                        {
                            osg::ref_ptr<osg::Material> osgMaterial = new osg::Material;
                            osgMaterial->setAmbient(osg::Material::FRONT_AND_BACK,
                                osg::Vec4f(material.pbrMetallicRoughness.baseColorFactor[0],
                                    material.pbrMetallicRoughness.baseColorFactor[1],
                                    material.pbrMetallicRoughness.baseColorFactor[2],
                                    material.pbrMetallicRoughness.baseColorFactor[3]));
                            osgMaterial->setDiffuse(osg::Material::FRONT_AND_BACK,
                                osg::Vec4f(material.pbrMetallicRoughness.baseColorFactor[0],
                                    material.pbrMetallicRoughness.baseColorFactor[1],
                                    material.pbrMetallicRoughness.baseColorFactor[2],
                                    material.pbrMetallicRoughness.baseColorFactor[3]));
                            stateSet->setAttributeAndModes(osgMaterial);
                        }

                        // Add base color texture if present
                        if (material.pbrMetallicRoughness.baseColorTexture.index >= 0)
                        {
                            const tinygltf::Texture& texture
                                = model.textures[material.pbrMetallicRoughness.baseColorTexture.index];
                            const tinygltf::Image& image = model.images[texture.source];
                            if (!image.uri.empty())
                            {
                                osg::ref_ptr<osg::Image> osgImage
                                    = imageManager->getImage(VFS::Path::Normalized(image.uri));
                                if (osgImage)
                                {
                                    osg::ref_ptr<osg::Texture2D> osgTexture = new osg::Texture2D(osgImage);
                                    stateSet->setTextureAttributeAndModes(0, osgTexture);
                                }
                            }
                        }

                        geometry->setStateSet(stateSet);
                    }

                    group->addChild(geometry);
                }
            }

            // Add children
            for (int child : node.children)
            {
                osg::ref_ptr<osg::Node> childNode = createNodeFromGltfNode(model, model.nodes[child], imageManager);
                if (childNode)
                    group->addChild(childNode);
            }

            return group;
        }
    }

    osg::ref_ptr<osg::Node> Loader::load(
        const std::string& filename, Resource::ImageManager* imageManager, Resource::BgsmFileManager* materialManager)
    {
        tinygltf::Model model;
        tinygltf::TinyGLTF loader;
        std::string err, warn;

        bool ret = false;
        if (filename.ends_with(".glb"))
            ret = loader.LoadBinaryFromFile(&model, &err, &warn, filename);
        else
            ret = loader.LoadASCIIFromFile(&model, &err, &warn, filename);

        if (!warn.empty())
            Log(Debug::Warning) << "tinygltf warning: " << warn;
        if (!err.empty())
            Log(Debug::Error) << "tinygltf error: " << err;
        if (!ret)
            return nullptr;

        return load(model, imageManager, materialManager);
    }

    osg::ref_ptr<osg::Node> Loader::load(
        const tinygltf::Model& model, Resource::ImageManager* imageManager, Resource::BgsmFileManager* materialManager)
    {
        osg::ref_ptr<osg::Group> root = new osg::Group;

        // Process scenes
        for (const auto& scene : model.scenes)
        {
            for (int nodeIndex : scene.nodes)
            {
                osg::ref_ptr<osg::Node> node = createNodeFromGltfNode(model, model.nodes[nodeIndex], imageManager);
                if (node)
                    root->addChild(node);
            }
        }

        // Check if the model uses skinning
        bool hasSkinning = false;
        for (const auto& mesh : model.meshes)
        {
            for (const auto& primitive : mesh.primitives)
            {
                if (primitive.attributes.find("JOINTS_0") != primitive.attributes.end())
                {
                    hasSkinning = true;
                    break;
                }
            }
            if (hasSkinning)
                break;
        }

        if (hasSkinning)
        {
            osg::ref_ptr<SceneUtil::Skeleton> skel = new SceneUtil::Skeleton;
            skel->setStateSet(root->getStateSet());
            skel->setName(root->getName());
            skel->setUserDataContainer(root->getUserDataContainer());
            for (unsigned int i = 0; i < root->getNumChildren(); ++i)
                skel->addChild(root->getChild(i));
            root->removeChildren(0, root->getNumChildren());
            root = skel;
        }

        return root;
    }

    void Loader::setShowMarkers(bool show)
    {
        sShowMarkers = show;
    }

    bool Loader::getShowMarkers()
    {
        return sShowMarkers;
    }

    void Loader::setHiddenNodeMask(unsigned int mask)
    {
        sHiddenNodeMask = mask;
    }

    unsigned int Loader::getHiddenNodeMask()
    {
        return sHiddenNodeMask;
    }
}