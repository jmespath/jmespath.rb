# frozen_string_literal: true
module JMESPath
  # @api private
  module Nodes
    class Subexpression < Node
      def initialize(left, right)
        @left = left
        @right = right
      end

      def visit(value)
        @right.visit(@left.visit(value))
      end

      def optimize
        Chain.new(flatten).optimize
      end

      protected

      attr_reader :left, :right

      # Returns the nodes of nested subexpressions as a flat list, in the
      # order they are evaluated. For example, `a.b.c` is parsed as
      # `(a.b).c` and is returned as `[a, b, c]`.
      def flatten
        nodes = []
        stack = [self]
        until stack.empty?
          node = stack.pop
          if node.is_a?(Subexpression)
            stack.push(node.right, node.left)
          else
            nodes << node
          end
        end
        nodes
      end
    end

    class Chain
      def initialize(children)
        @children = children
      end

      def visit(value)
        @children.reduce(value) do |v, child|
          child.visit(v)
        end
      end

      # Replaces each run of consecutive fields, such as `a.b.c`, with a
      # single node that looks up all of the keys.
      def optimize
        children = []
        fields = []
        @children.each do |child|
          child = child.optimize
          if child.is_a?(Field)
            fields << child
          else
            children << Field.merge(fields) unless fields.empty?
            children << child
            fields = []
          end
        end
        children << Field.merge(fields) unless fields.empty?
        Chain.new(children)
      end
    end
  end
end
