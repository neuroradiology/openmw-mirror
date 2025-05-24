#include "loader.hpp"

#include <osg/Geometry>
#include <osg/Group>
#include <osg/Image>
#include <osg/Material>
#include <osg/MatrixTransform>
#include <osg/Node>
#include <osg/StateSet>
#include <osg/Texture2D>
#include <osgAnimation/Animation>
#include <osgAnimation/BasicAnimationManager>
#include <osgAnimation/Channel>
#include <osgAnimation/Keyframe>
#include <osgAnimation/UpdateMatrixTransform>

#include <components/debug/debuglog.hpp>
#include <components/resource/bgsmfilemanager.hpp>
#include <components/resource/imagemanager.hpp>
#include <components/sceneutil/riggeometry.hpp>
#include <components/sceneutil/skeleton.hpp>
#include <components/vfs/pathutil.hpp>
#include <components/misc/strings/lower.hpp>

#include <tiny_gltf.h>
#include <filesystem>
#include <fstream>
#include <functional>

namespace GltfOsg
{
    namespace
    {
        bool sShowMarkers = false;
        unsigned int sHiddenNodeMask = 0;

        struct GltfFileLoaderContext {
            std::filesystem::path basePath;
            Resource::ImageManager* imageManager;
            std::string vfsBasePath; // The VFS path of the GLTF file's directory
        };

        std::filesystem::path resolvePath(const std::string& filepath, const GltfFileLoaderContext* ctx)
        {
            std::filesystem::path path(filepath);
            if (path.is_absolute())
                return path;
            
            // Handle both forward and backward slashes
            std::string normalized = filepath;
            std::replace(normalized.begin(), normalized.end(), '\\', '/');
            path = ctx->basePath / normalized;
            
            // Log the resolved path for debugging
            Log(Debug::Verbose) << "Resolving path: " << filepath << " to " << path.string();
            return path;
        }

        bool FileExists(const std::string& abs_filename, void* user_data)
        {
            auto* ctx = static_cast<GltfFileLoaderContext*>(user_data);
            std::filesystem::path path = resolvePath(abs_filename, ctx);
            bool exists = std::filesystem::exists(path);
            if (!exists)
                Log(Debug::Verbose) << "File not found: " << path.string();
            return exists;
        }

        std::string ExpandFilePath(const std::string& filepath, void* user_data)
        {
            auto* ctx = static_cast<GltfFileLoaderContext*>(user_data);
            return resolvePath(filepath, ctx).string();
        }

        bool ReadWholeFile(std::vector<unsigned char>* out, std::string* err,
            const std::string& filepath, void* user_data)
        {
            try
            {
                auto* ctx = static_cast<GltfFileLoaderContext*>(user_data);
                std::filesystem::path path = resolvePath(filepath, ctx);
                std::ifstream file(path, std::ios::binary);
                if (!file)
                {
                    if (err)
                        *err = "Failed to open file: " + path.string();
                    Log(Debug::Verbose) << "Failed to open file: " << path.string();
                    return false;
                }

                file.seekg(0, std::ios::end);
                size_t size = file.tellg();
                file.seekg(0, std::ios::beg);

                out->resize(size);
                file.read(reinterpret_cast<char*>(out->data()), size);
                return true;
            }
            catch (const std::exception& e)
            {
                if (err)
                    *err = e.what();
                Log(Debug::Verbose) << "Error reading file: " << e.what();
                return false;
            }
        }

        osg::ref_ptr<osg::Node> createNodeFromGltfNode(
            const tinygltf::Model& model, const tinygltf::Node& node, const GltfFileLoaderContext* ctx)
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

            // --- BEGIN: GLTF SKINNING SUPPORT ---
            // If this node is a joint root (has a skin), build skeleton and rig geometry
            int skinIndex = node.skin;
            // If this node references a skin
            if (skinIndex >= 0 && skinIndex < (int)model.skins.size()) {
                const tinygltf::Skin& skin = model.skins[skinIndex];
                
                // Debug: Log skin information
                Log(Debug::Verbose) << "Processing skin " << skinIndex << " with " << skin.joints.size() << " joints";
                Log(Debug::Verbose) << "Skin name: " << (skin.name.empty() ? "unnamed" : skin.name);
                
                // Debug: Log all joints and their names
                Log(Debug::Verbose) << "Joint list:";
                for (size_t i = 0; i < skin.joints.size(); ++i) {
                    int jointIdx = skin.joints[i];
                    const tinygltf::Node& jointNode = model.nodes[jointIdx];
                    Log(Debug::Verbose) << "  Joint " << i << " (node " << jointIdx << "): " 
                        << jointNode.name << " -> " << Misc::StringUtils::lowerCase(jointNode.name);
                }

                // Build skeleton
                osg::ref_ptr<SceneUtil::Skeleton> skeleton = new SceneUtil::Skeleton;
                std::map<int, osg::ref_ptr<osg::MatrixTransform>> boneNodes;

                // First pass: Create all bone nodes
                Log(Debug::Verbose) << "Creating bone nodes:";
                for (int jointIdx : skin.joints) {
                    const tinygltf::Node& jointNode = model.nodes[jointIdx];
                    osg::ref_ptr<osg::MatrixTransform> bone = new osg::MatrixTransform;
                    std::string boneName = jointNode.name;
                    bone->setName(boneName);
                    Log(Debug::Verbose) << "  Created bone: " << boneName;
                    
                    // Set transform from jointNode.translation/rotation/scale
                    osg::Matrixf mat;
                    mat.makeIdentity();
                    if (!jointNode.matrix.empty()) {
                        for (int i = 0; i < 16; ++i)
                            mat.ptr()[i] = static_cast<float>(jointNode.matrix[i]);
                    } else {
                        if (!jointNode.translation.empty())
                            mat.preMultTranslate(osg::Vec3f(jointNode.translation[0], jointNode.translation[1], jointNode.translation[2]));
                        if (!jointNode.rotation.empty())
                            mat.preMultRotate(osg::Quat(jointNode.rotation[0], jointNode.rotation[1], jointNode.rotation[2], jointNode.rotation[3]));
                        if (!jointNode.scale.empty())
                            mat.preMultScale(osg::Vec3f(jointNode.scale[0], jointNode.scale[1], jointNode.scale[2]));
                    }
                    bone->setMatrix(mat);
                    boneNodes[jointIdx] = bone;
                }

                // Second pass: Build hierarchy
                Log(Debug::Verbose) << "Building bone hierarchy:";
                for (int jointIdx : skin.joints) {
                    const tinygltf::Node& jointNode = model.nodes[jointIdx];
                    std::string parentName = jointNode.name;
                    Log(Debug::Verbose) << "  Processing joint " << parentName << " children:";
                    for (int childIdx : jointNode.children) {
                        // If child is also a joint, add as child
                        if (boneNodes.find(childIdx) != boneNodes.end()) {
                            std::string childName = model.nodes[childIdx].name;
                            Log(Debug::Verbose) << "    Adding child: " << childName;
                            boneNodes[jointIdx]->addChild(boneNodes[childIdx]);
                        }
                    }
                }

                // Third pass: Add root bones to skeleton
                Log(Debug::Verbose) << "Adding root bones to skeleton:";
                for (int jointIdx : skin.joints) {
                    // If this joint is not a child of any other joint, it's a root
                    bool isRoot = true;
                    for (const auto& [parentIdx, _] : boneNodes) {
                        const tinygltf::Node& parentNode = model.nodes[parentIdx];
                        if (std::find(parentNode.children.begin(), parentNode.children.end(), jointIdx) != parentNode.children.end()) {
                            isRoot = false;
                            break;
                        }
                    }
                    if (isRoot) {
                        Log(Debug::Verbose) << "  Adding root bone: " << model.nodes[jointIdx].name;
                        skeleton->addChild(boneNodes[jointIdx]);
                    }
                }

                // Debug: Log bone info for RigGeometry
                if (skin.inverseBindMatrices >= 0) {
                    Log(Debug::Verbose) << "Bone info for RigGeometry:";
                    
                    // Helper function to recursively log bone hierarchy
                    std::function<void(osg::Node*, int)> logBoneHierarchy = [&](osg::Node* node, int depth) {
                        std::string indent(depth * 2, ' ');
                        Log(Debug::Verbose) << indent << "Bone: " << node->getName();
                        if (osg::Group* group = node->asGroup()) {
                            for (unsigned int i = 0; i < group->getNumChildren(); ++i) {
                                logBoneHierarchy(group->getChild(i), depth + 1);
                            }
                        }
                    };
                    
                    // Log all bones in the skeleton
                    Log(Debug::Verbose) << "Skeleton bones:";
                    for (unsigned int i = 0; i < skeleton->getNumChildren(); ++i) {
                        logBoneHierarchy(skeleton->getChild(i), 1);
                    }
                    
                    // Log bones being set in RigGeometry
                    Log(Debug::Verbose) << "Setting bones in RigGeometry:";
                    for (size_t j = 0; j < skin.joints.size(); ++j) {
                        std::string boneName = model.nodes[skin.joints[j]].name;
                        Log(Debug::Verbose) << "  Bone " << j << ": " << boneName;
                    }
                }

                // Add skeleton to group
                group->addChild(skeleton);

                // Process animations
                if (!model.animations.empty()) {
                    Log(Debug::Verbose) << "Processing " << model.animations.size() << " animations";
                    osg::ref_ptr<osgAnimation::BasicAnimationManager> animManager = new osgAnimation::BasicAnimationManager;
                    
                    osg::ref_ptr<osgAnimation::Animation> firstAnim;
                    for (const auto& gltfAnim : model.animations) {
                        Log(Debug::Verbose) << "Processing animation: " << (gltfAnim.name.empty() ? "unnamed" : gltfAnim.name);
                        osg::ref_ptr<osgAnimation::Animation> anim = new osgAnimation::Animation;
                        anim->setName(gltfAnim.name);
                        if (!firstAnim)
                            firstAnim = anim;
                        
                        // Process each channel in the animation
                        for (const auto& channel : gltfAnim.channels) {
                            const tinygltf::AnimationSampler& sampler = gltfAnim.samplers[channel.sampler];
                            const tinygltf::Node& targetNode = model.nodes[channel.target_node];
                            std::string targetName = targetNode.name;  // Keep original case
                            
                            Log(Debug::Verbose) << "  Channel target: " << targetName << " path: " << channel.target_path;
                            
                            // Get keyframe times
                            const tinygltf::Accessor& timeAccessor = model.accessors[sampler.input];
                            const tinygltf::BufferView& timeView = model.bufferViews[timeAccessor.bufferView];
                            const tinygltf::Buffer& timeBuffer = model.buffers[timeView.buffer];
                            const float* timeData = reinterpret_cast<const float*>(&timeBuffer.data[timeView.byteOffset + timeAccessor.byteOffset]);
                            
                            // Get keyframe values
                            const tinygltf::Accessor& valueAccessor = model.accessors[sampler.output];
                            const tinygltf::BufferView& valueView = model.bufferViews[valueAccessor.bufferView];
                            const tinygltf::Buffer& valueBuffer = model.buffers[valueView.buffer];
                            const float* valueData = reinterpret_cast<const float*>(&valueBuffer.data[valueView.byteOffset + valueAccessor.byteOffset]);
                            
                            // Create channel based on target path
                            if (channel.target_path == "translation") {
                                osg::ref_ptr<osgAnimation::Vec3KeyframeContainer> keyframes = new osgAnimation::Vec3KeyframeContainer;
                                for (size_t i = 0; i < timeAccessor.count; ++i) {
                                    keyframes->push_back(osgAnimation::Vec3Keyframe(
                                        timeData[i],
                                        osg::Vec3(valueData[i * 3], valueData[i * 3 + 1], valueData[i * 3 + 2])));
                                }
                                osg::ref_ptr<osgAnimation::Vec3LinearChannel> channel = new osgAnimation::Vec3LinearChannel;
                                channel->setName(targetName + "_translate");
                                channel->setTargetName(targetName);
                                channel->getOrCreateSampler()->setKeyframeContainer(keyframes);
                                anim->addChannel(channel);
                            }
                            else if (channel.target_path == "rotation") {
                                osg::ref_ptr<osgAnimation::QuatKeyframeContainer> keyframes = new osgAnimation::QuatKeyframeContainer;
                                for (size_t i = 0; i < timeAccessor.count; ++i) {
                                    // GLTF uses xyzw, OSG uses wxyz
                                    keyframes->push_back(osgAnimation::QuatKeyframe(
                                        timeData[i],
                                        osg::Quat(valueData[i * 4 + 3], valueData[i * 4], valueData[i * 4 + 1], valueData[i * 4 + 2])));
                                }
                                osg::ref_ptr<osgAnimation::QuatSphericalLinearChannel> channel = new osgAnimation::QuatSphericalLinearChannel;
                                channel->setName(targetName + "_rotate");
                                channel->setTargetName(targetName);
                                channel->getOrCreateSampler()->setKeyframeContainer(keyframes);
                                anim->addChannel(channel);
                            }
                            else if (channel.target_path == "scale") {
                                osg::ref_ptr<osgAnimation::Vec3KeyframeContainer> keyframes = new osgAnimation::Vec3KeyframeContainer;
                                for (size_t i = 0; i < timeAccessor.count; ++i) {
                                    keyframes->push_back(osgAnimation::Vec3Keyframe(
                                        timeData[i],
                                        osg::Vec3(valueData[i * 3], valueData[i * 3 + 1], valueData[i * 3 + 2])));
                                }
                                osg::ref_ptr<osgAnimation::Vec3LinearChannel> channel = new osgAnimation::Vec3LinearChannel;
                                channel->setName(targetName + "_scale");
                                channel->setTargetName(targetName);
                                channel->getOrCreateSampler()->setKeyframeContainer(keyframes);
                                anim->addChannel(channel);
                            }
                        }
                        
                        // Set animation duration
                        if (!gltfAnim.channels.empty()) {
                            const tinygltf::AnimationSampler& firstSampler = gltfAnim.samplers[gltfAnim.channels[0].sampler];
                            const tinygltf::Accessor& timeAccessor = model.accessors[firstSampler.input];
                            const tinygltf::BufferView& timeView = model.bufferViews[timeAccessor.bufferView];
                            const tinygltf::Buffer& timeBuffer = model.buffers[timeView.buffer];
                            const float* timeData = reinterpret_cast<const float*>(&timeBuffer.data[timeView.byteOffset + timeAccessor.byteOffset]);
                            
                            float duration = timeData[timeAccessor.count - 1];
                            anim->setDuration(duration);
                            Log(Debug::Verbose) << "  Animation duration: " << duration;
                        }
                        
                        animManager->registerAnimation(anim);
                    }
                    
                    // Set the animation manager on the skeleton
                    skeleton->setUpdateCallback(animManager.get());

                    // Debug: List all MatrixTransform node names in the skeleton
                    Log(Debug::Verbose) << "\n=== Skeleton MatrixTransform Node Names ===";
                    std::function<void(osg::Node*, int)> logMatrixTransforms = [&](osg::Node* node, int depth) {
                        if (auto* mt = dynamic_cast<osg::MatrixTransform*>(node)) {
                            std::string indent(depth * 2, ' ');
                            Log(Debug::Verbose) << indent << "MatrixTransform: '" << mt->getName() << "'";
                        }
                        if (auto* group = node->asGroup()) {
                            for (unsigned int i = 0; i < group->getNumChildren(); ++i)
                                logMatrixTransforms(group->getChild(i), depth + 1);
                        }
                    };
                    for (unsigned int i = 0; i < skeleton->getNumChildren(); ++i)
                        logMatrixTransforms(skeleton->getChild(i), 1);

                    // Debug: List all animation channel target names
                    Log(Debug::Verbose) << "\n=== Animation Channel Target Names ===";
                    for (const auto& gltfAnim : model.animations) {
                        for (const auto& channel : gltfAnim.channels) {
                            const tinygltf::Node& targetNode = model.nodes[channel.target_node];
                            Log(Debug::Verbose) << "Channel target: '" << targetNode.name << "' path: " << channel.target_path;
                        }
                    }
                    Log(Debug::Verbose) << "=== End Animation/Skeleton Debug ===\n";

                    // Start playing the first animation
                    if (firstAnim)
                        animManager->playAnimation(firstAnim.get(), 0, 1.0);
                }

                // For each mesh referencing this skin, create RigGeometry and assign bone weights
                for (int meshIdx = 0; meshIdx < (int)model.meshes.size(); ++meshIdx) {
                    const tinygltf::Mesh& mesh = model.meshes[meshIdx];
                    // Find nodes that reference this mesh and this skin
                    for (size_t nodeIdx = 0; nodeIdx < model.nodes.size(); ++nodeIdx) {
                        const tinygltf::Node& meshNode = model.nodes[nodeIdx];
                        if (meshNode.mesh == meshIdx && meshNode.skin == skinIndex) {
                            // For each primitive in the mesh
                            for (const auto& primitive : mesh.primitives) {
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

                                // Fill vertex data
                                for (size_t i = 0; i < posAccessor.count; ++i)
                                {
                                    vertices->push_back(osg::Vec3f(posData[i * 3], posData[i * 3 + 1], posData[i * 3 + 2]));
                                    if (normalData)
                                        normals->push_back(
                                            osg::Vec3f(normalData[i * 3], normalData[i * 3 + 1], normalData[i * 3 + 2]));
                                    if (texcoordData)
                                        texcoords->push_back(osg::Vec2f(texcoordData[i * 2], 1.0f - texcoordData[i * 2 + 1]));
                                }

                                // Set vertex data
                                geometry->setVertexArray(vertices);
                                if (!normals->empty())
                                    geometry->setNormalArray(normals, osg::Array::BIND_PER_VERTEX);
                                if (!texcoords->empty())
                                    geometry->setTexCoordArray(0, texcoords);

                                // Get joint indices and weights
                                std::vector<SceneUtil::RigGeometry::BoneInfo> boneInfo;
                                std::vector<SceneUtil::RigGeometry::VertexWeights> influences;
                                // Fill boneInfo from skin.joints and skin.inverseBindMatrices
                                if (skin.inverseBindMatrices >= 0) {
                                    const tinygltf::Accessor& ibmAccessor = model.accessors[skin.inverseBindMatrices];
                                    const tinygltf::BufferView& ibmView = model.bufferViews[ibmAccessor.bufferView];
                                    const tinygltf::Buffer& ibmBuffer = model.buffers[ibmView.buffer];
                                    const float* ibmData = reinterpret_cast<const float*>(&ibmBuffer.data[ibmView.byteOffset + ibmAccessor.byteOffset]);
                                    for (size_t j = 0; j < skin.joints.size(); ++j) {
                                        SceneUtil::RigGeometry::BoneInfo info;
                                        info.mName = Misc::StringUtils::lowerCase(model.nodes[skin.joints[j]].name);
                                        osg::Matrixf mat;
                                        for (int k = 0; k < 16; ++k)
                                            mat.ptr()[k] = ibmData[j * 16 + k];
                                        info.mInvBindMatrix = mat;
                                        // TODO: Set mBoundSphere if needed
                                        boneInfo.push_back(info);
                                    }
                                }
                                // Fill influences from JOINTS_0 and WEIGHTS_0 attributes
                                if (primitive.attributes.count("JOINTS_0") && primitive.attributes.count("WEIGHTS_0")) {
                                    const tinygltf::Accessor& jointsAccessor = model.accessors[primitive.attributes.at("JOINTS_0")];
                                    const tinygltf::BufferView& jointsView = model.bufferViews[jointsAccessor.bufferView];
                                    const tinygltf::Buffer& jointsBuffer = model.buffers[jointsView.buffer];
                                    const unsigned short* jointsData = reinterpret_cast<const unsigned short*>(&jointsBuffer.data[jointsView.byteOffset + jointsAccessor.byteOffset]);
                                    const tinygltf::Accessor& weightsAccessor = model.accessors[primitive.attributes.at("WEIGHTS_0")];
                                    const tinygltf::BufferView& weightsView = model.bufferViews[weightsAccessor.bufferView];
                                    const tinygltf::Buffer& weightsBuffer = model.buffers[weightsView.buffer];
                                    const float* weightsData = reinterpret_cast<const float*>(&weightsBuffer.data[weightsView.byteOffset + weightsAccessor.byteOffset]);
                                    size_t vertexCount = jointsAccessor.count;
                                    influences.resize(vertexCount);
                                    for (size_t v = 0; v < vertexCount; ++v) {
                                        for (int k = 0; k < 4; ++k) {
                                            unsigned short joint = jointsData[v * 4 + k];
                                            float weight = weightsData[v * 4 + k];
                                            if (weight > 0.0f && joint < skin.joints.size()) {
                                                // Map joint index to bone index in skin.joints
                                                influences[v].emplace_back(joint, weight);
                                            }
                                        }
                                    }
                                }
                                osg::ref_ptr<SceneUtil::RigGeometry> rig = new SceneUtil::RigGeometry;
                                rig->setSourceGeometry(geometry);
                                rig->setBoneInfo(std::move(boneInfo));
                                rig->setInfluences(influences);
                                
                                skeleton->addChild(rig);
                            }
                        }
                    }
                }
            }
            // --- END: GLTF SKINNING SUPPORT ---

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
                            texcoords->push_back(osg::Vec2f(texcoordData[i * 2], 1.0f - texcoordData[i * 2 + 1]));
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
                                // Use a VFS-relative path
                                std::string vfsPath = "Meshes/" + image.uri;
                                Log(Debug::Verbose) << "Loading texture from VFS path: " << vfsPath;
                                
                                osg::ref_ptr<osg::Image> osgImage = ctx->imageManager->getImage(VFS::Path::Normalized(vfsPath));
                                if (osgImage)
                                {
                                    osg::ref_ptr<osg::Texture2D> osgTexture = new osg::Texture2D(osgImage);
                                    stateSet->setTextureAttributeAndModes(0, osgTexture);
                                }
                                else
                                {
                                    Log(Debug::Warning) << "Failed to load texture: " << vfsPath;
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
                osg::ref_ptr<osg::Node> childNode = createNodeFromGltfNode(model, model.nodes[child], ctx);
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

        // Set up custom file loader context and callbacks
        std::filesystem::path basePath = std::filesystem::path(filename).parent_path();
        Log(Debug::Verbose) << "Loading GLTF file from: " << filename;
        Log(Debug::Verbose) << "Base path for assets: " << basePath.string();

        // Use a VFS-relative path
        std::string vfsBasePath = "Meshes";
        Log(Debug::Verbose) << "VFS base path: " << vfsBasePath;

        GltfFileLoaderContext ctx{basePath, imageManager, vfsBasePath};
        tinygltf::FsCallbacks callbacks;
        callbacks.FileExists = FileExists;
        callbacks.ExpandFilePath = ExpandFilePath;
        callbacks.ReadWholeFile = ReadWholeFile;
        callbacks.user_data = &ctx;
        loader.SetFsCallbacks(callbacks);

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
            throw std::runtime_error("Failed to load glTF file: " + filename);

        // Debug logging for the loaded model
        Log(Debug::Verbose) << "\n=== GLTF Model Debug Information ===";
        Log(Debug::Verbose) << "File: " << filename;
        Log(Debug::Verbose) << "Number of nodes: " << model.nodes.size();
        Log(Debug::Verbose) << "Number of meshes: " << model.meshes.size();
        Log(Debug::Verbose) << "Number of skins: " << model.skins.size();
        Log(Debug::Verbose) << "Number of animations: " << model.animations.size();
        Log(Debug::Verbose) << "Number of materials: " << model.materials.size();
        Log(Debug::Verbose) << "Number of textures: " << model.textures.size();
        Log(Debug::Verbose) << "Number of images: " << model.images.size();

        // Log node hierarchy
        Log(Debug::Verbose) << "\n=== Node Hierarchy ===";
        for (size_t i = 0; i < model.nodes.size(); ++i) {
            const auto& node = model.nodes[i];
            Log(Debug::Verbose) << "Node " << i << ": " << (node.name.empty() ? "unnamed" : node.name);
            Log(Debug::Verbose) << "  Mesh index: " << node.mesh;
            Log(Debug::Verbose) << "  Skin index: " << node.skin;
            Log(Debug::Verbose) << "  Number of children: " << node.children.size();
            if (!node.children.empty()) {
                Log(Debug::Verbose) << "  Children indices: ";
                for (int child : node.children)
                    Log(Debug::Verbose) << "    " << child;
            }
        }

        // Log mesh information
        Log(Debug::Verbose) << "\n=== Mesh Information ===";
        for (size_t i = 0; i < model.meshes.size(); ++i) {
            const auto& mesh = model.meshes[i];
            Log(Debug::Verbose) << "Mesh " << i << ": " << (mesh.name.empty() ? "unnamed" : mesh.name);
            Log(Debug::Verbose) << "  Number of primitives: " << mesh.primitives.size();
            for (size_t j = 0; j < mesh.primitives.size(); ++j) {
                const auto& primitive = mesh.primitives[j];
                Log(Debug::Verbose) << "  Primitive " << j << ":";
                Log(Debug::Verbose) << "    Material index: " << primitive.material;
                Log(Debug::Verbose) << "    Indices index: " << primitive.indices;
                Log(Debug::Verbose) << "    Attributes:";
                for (const auto& attr : primitive.attributes) {
                    Log(Debug::Verbose) << "      " << attr.first << ": " << attr.second;
                }
            }
        }

        // Log skin information
        Log(Debug::Verbose) << "\n=== Skin Information ===";
        for (size_t i = 0; i < model.skins.size(); ++i) {
            const auto& skin = model.skins[i];
            Log(Debug::Verbose) << "Skin " << i << ": " << (skin.name.empty() ? "unnamed" : skin.name);
            Log(Debug::Verbose) << "  Inverse bind matrices accessor: " << skin.inverseBindMatrices;
            Log(Debug::Verbose) << "  Skeleton root node: " << skin.skeleton;
            Log(Debug::Verbose) << "  Number of joints: " << skin.joints.size();
            Log(Debug::Verbose) << "  Joint indices:";
            for (int joint : skin.joints) {
                Log(Debug::Verbose) << "    " << joint << " (" << model.nodes[joint].name << ")";
            }
        }

        // Log animation information
        Log(Debug::Verbose) << "\n=== Animation Information ===";
        for (size_t i = 0; i < model.animations.size(); ++i) {
            const auto& anim = model.animations[i];
            Log(Debug::Verbose) << "Animation " << i << ": " << (anim.name.empty() ? "unnamed" : anim.name);
            Log(Debug::Verbose) << "  Number of channels: " << anim.channels.size();
            Log(Debug::Verbose) << "  Number of samplers: " << anim.samplers.size();
            for (size_t j = 0; j < anim.channels.size(); ++j) {
                const auto& channel = anim.channels[j];
                Log(Debug::Verbose) << "  Channel " << j << ":";
                Log(Debug::Verbose) << "    Target node: " << channel.target_node;
                Log(Debug::Verbose) << "    Target path: " << channel.target_path;
                Log(Debug::Verbose) << "    Sampler index: " << channel.sampler;
            }
        }

        // Log material information
        Log(Debug::Verbose) << "\n=== Material Information ===";
        for (size_t i = 0; i < model.materials.size(); ++i) {
            const auto& material = model.materials[i];
            Log(Debug::Verbose) << "Material " << i << ": " << (material.name.empty() ? "unnamed" : material.name);
            Log(Debug::Verbose) << "  Base color texture index: " << material.pbrMetallicRoughness.baseColorTexture.index;
            Log(Debug::Verbose) << "  Base color factor: [" 
                << material.pbrMetallicRoughness.baseColorFactor[0] << ", "
                << material.pbrMetallicRoughness.baseColorFactor[1] << ", "
                << material.pbrMetallicRoughness.baseColorFactor[2] << ", "
                << material.pbrMetallicRoughness.baseColorFactor[3] << "]";
        }

        Log(Debug::Verbose) << "\n=== End of GLTF Model Debug Information ===\n";

        return createNodeFromGltfNode(model, model.nodes[0], &ctx);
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