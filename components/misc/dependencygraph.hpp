#include <vector>

namespace Misc
{
    class DependencyGraph
    {
    public:
        using Node = size_t;
        using Rating = double;

        Node insert(Rating rating = 0.0);
        bool multiEdge(Node target, const std::vector<Node>& source);
        bool multiEdge(const std::vector<Node>& target, Node source);
        size_t size() const { return mParents.size(); }

        std::vector<Node> sequence() const;

        void clear()
        {
            mParents.clear();
            mChildren.clear();
        }

    private:
        std::vector<std::vector<Node>> mParents;
        std::vector<std::vector<Node>> mChildren;
        std::vector<Rating> mRatings;

        bool validateTree() const;
    };
}
