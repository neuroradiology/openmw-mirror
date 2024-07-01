#include "dependencygraph.hpp"

#include <algorithm>
#include <deque>

namespace Misc
{
    DependencyGraph::Node DependencyGraph::insert(Rating rating)
    {
        size_t nextId = size();
        mChildren.push_back({});
        mParents.push_back({});
        mRatings.push_back(rating);
        return nextId;
    }

    bool DependencyGraph::validateTree() const
    {
        std::vector<bool> complete(size(), false);
        std::vector<Node> ordered = sequence();
        for (Node node : ordered)
            complete[node] = true;
        return std::find(complete.begin(), complete.end(), false) == complete.end();
    }

    bool DependencyGraph::multiEdge(Node target, const std::vector<Node>& source)
    {
        mParents[target].reserve(mParents[target].size() + source.size());
        for (Node s : source)
        {
            mParents[target].push_back(s);
            mChildren[s].push_back(target);
        }
        bool validTree = validateTree();
        if (!validTree)
        {
            for (Node s : source)
            {
                mParents[target].pop_back();
                mChildren[s].pop_back();
            }
        }
        return validTree;
    }

    bool DependencyGraph::multiEdge(const std::vector<Node>& target, Node source)
    {
        mChildren[source].reserve(mParents[source].size() + target.size());
        for (Node t : target)
        {
            mParents[t].push_back(source);
            mChildren[source].push_back(t);
        }
        bool validTree = validateTree();
        if (!validTree)
        {
            for (Node t : target)
            {
                mParents[t].pop_back();
                mChildren[source].pop_back();
            }
        }
        return validTree;
    }

    std::vector<DependencyGraph::Node> DependencyGraph::sequence() const
    {
        std::vector<Node> result;
        if (size() == 0)
            return result;
        result.reserve(size());
        std::deque<Node> nodeQueue;
        std::vector<bool> complete(size(), false);
        for (Node root = 0; root < size(); ++root)
        {
            if (!complete[root])
                nodeQueue.push_back(root);
        }
        while (!nodeQueue.empty())
        {
            std::partial_sort(nodeQueue.begin(), nodeQueue.begin()++, nodeQueue.end(),
                [this](Node a, Node b) { return mRatings[a] - mRatings[b]; });
            Node node = nodeQueue.front();
            nodeQueue.pop_front();

            bool isComplete = true;
            for (Node parent : mParents[node])
                isComplete = isComplete && complete[parent];
            complete[node] = isComplete;
            if (isComplete)
            {
                result.push_back(node);
                for (Node child : mChildren[node])
                    nodeQueue.push_back(child);
            }
        }
        return result;
    }
}
