# frozen_string_literal: true
module JMESPath
  # @api private
  module Nodes
    class Field < Node
      def initialize(key)
        @key = key
        @key_sym = key.respond_to?(:to_sym) ? key.to_sym : nil
      end

      def visit(value)
        if value.respond_to?(:to_ary) && @key.is_a?(Integer)
          element_at(value.to_ary, @key)
        elsif value.respond_to?(:to_hash)
          value = value.to_hash
          if value.key?(@key)
            value[@key]
          elsif @key_sym && value.key?(@key_sym)
            value[@key_sym]
          end
        elsif value.is_a?(Struct) && @key_sym
          struct_member(value, @key_sym)
        end
      end

      # @param [Array<Field>] fields One or more consecutive fields.
      # @return [Field] A single field that looks up the keys of all of them.
      def self.merge(fields)
        if fields.size == 1
          fields.first
        else
          ChainedField.new(fields.flat_map(&:keys))
        end
      end

      def keys
        [@key]
      end

      private

      # Returns nil when the index is too large for Ruby to use as an index.
      def element_at(array, index)
        array[index]
      rescue RangeError
        nil
      end

      # Returns nil when the name is a method of the struct that is not one
      # of its members, such as `to_s`.
      def struct_member(struct, name)
        struct[name] if struct.respond_to?(name)
      rescue NameError
        nil
      end
    end

    class ChainedField < Field
      def initialize(keys)
        @keys = keys
        @key_syms = keys.each_with_object({}) do |k, syms|
          syms[k] = k.to_sym if k.respond_to?(:to_sym)
        end
      end

      def visit(obj)
        @keys.reduce(obj) do |value, key|
          if value.respond_to?(:to_ary) && key.is_a?(Integer)
            element_at(value.to_ary, key)
          elsif value.respond_to?(:to_hash)
            value = value.to_hash
            if value.key?(key)
              value[key]
            elsif (sym = @key_syms[key]) && value.key?(sym)
              value[sym]
            end
          elsif value.is_a?(Struct) && (sym = @key_syms[key])
            struct_member(value, sym)
          end
        end
      end

      attr_reader :keys
    end
  end
end
