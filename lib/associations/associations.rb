module ActiveHash
  module Associations

    module ActiveRecordExtensions
      def self.extended(base)
        require_relative 'reflection_extensions'
      end

      def has_many(association_id, scope = nil, **options, &extension)
        super

        if options[:through]
          source_association_name = options[:source]&.to_s || association_id.to_s.singularize

          if options[:source_type]
            source_type = options[:source_type]
            source_foreign_key = "#{source_association_name}_id"

            define_method(association_id) do
              klass = source_type.safe_constantize
              if klass < ActiveHash::Base
                ids = send(options[:through]).map { |jm| jm.send(source_foreign_key) }.compact.uniq
                klass.where(id: ids)
              else
                super()
              end
            end
          else
            define_method(association_id) do
              through_klass = self.class.reflect_on_association(options[:through])&.klass
              reflection = through_klass&.reflect_on_association(source_association_name)
              source_klass = reflection&.class_name&.safe_constantize

              if source_klass && source_klass < ActiveHash::Base
                ids = send(options[:through]).map { |jm| jm.send(reflection.foreign_key) }.compact.uniq
                source_klass.where(source_klass.primary_key => ids)
              else
                super()
              end
            end
          end
        end
      end

      def belongs_to(name, scope = nil, **options)
        klass_name = options.key?(:class_name) ? options[:class_name] : name.to_s.camelize
        foreign_key = options[:foreign_key] || name.to_s.foreign_key

        super

        define_method(name) do
          klass = klass_name.safe_constantize
          if klass && klass < ActiveHash::Base
            klass.send("find_by_#{klass.primary_key}", send(foreign_key))
          else
            super()
          end
        end

        define_method("#{name}=") do |new_value|
          klass = klass_name.safe_constantize
          if klass && klass < ActiveHash::Base
            send("#{foreign_key}=", new_value ? new_value.send(klass.primary_key) : nil)
          else
            super(new_value)
          end
        end
      end

      def belongs_to_active_hash(association_id, options = {})
        options = {
          :class_name => association_id.to_s.camelize,
          :foreign_key => association_id.to_s.foreign_key,
          :shortcuts => []
        }.merge(options)
        # Define default primary_key with provided class_name if any
        options[:primary_key] ||= options[:class_name].safe_constantize.primary_key
        options[:shortcuts] = [options[:shortcuts]] unless options[:shortcuts].kind_of?(Array)

        define_method(association_id) do
          options[:class_name].safe_constantize.send("find_by_#{options[:primary_key]}", send(options[:foreign_key]))
        end

        define_method("#{association_id}=") do |new_value|
          send "#{options[:foreign_key]}=", new_value ? new_value.send(options[:primary_key]) : nil
        end

        options[:shortcuts].each do |shortcut|
          define_method("#{association_id}_#{shortcut}") do
            send(association_id).try(shortcut)
          end

          define_method("#{association_id}_#{shortcut}=") do |new_value|
            send "#{association_id}=", new_value ? options[:class_name].safe_constantize.send("find_by_#{shortcut}", new_value) : nil
          end
        end

        if ActiveRecord::Reflection.respond_to?(:create)
          if defined?(ActiveHash::Reflection::BelongsToReflection)
            reflection = ActiveHash::Reflection::BelongsToReflection.new(association_id.to_sym, nil, options, self)
          else
            reflection = ActiveRecord::Reflection.create(
              :belongs_to,
              association_id.to_sym,
              nil,
              options,
              self
            )
          end

          ActiveRecord::Reflection.add_reflection(
            self,
            association_id.to_sym,
            reflection
          )
        else
          method = ActiveRecord::Base.method(:create_reflection)
          if method.respond_to?(:parameters) && method.parameters.length == 5
            create_reflection(
              :belongs_to,
              association_id.to_sym,
              nil,
              options,
              self
            )
          else
            create_reflection(
              :belongs_to,
              association_id.to_sym,
              options,
              options[:class_name].safe_constantize
            )
          end
        end
      end
    end

    def self.included(base)
      base.extend Methods
    end

    module Methods
      def has_many(association_id, options = {})
        define_method("#{association_id.to_s.underscore.singularize}_ids") do
          public_send(association_id).map(&:id)
        end

        return has_many_through(association_id, options) if options[:through]

        has_many_options[association_id.to_s] = options

        define_method(association_id) do
          options = {
            :class_name => association_id.to_s.classify,
            :foreign_key => self.class.to_s.foreign_key,
            :primary_key => self.class.primary_key
          }.merge(options)

          klass = options[:class_name].safe_constantize
          primary_key_value = send(options[:primary_key])
          foreign_key = options[:foreign_key].to_sym

          if Object.const_defined?(:ActiveRecord) && ActiveRecord.const_defined?(:Relation) && klass < ActiveRecord::Relation
            klass.where(foreign_key => primary_key_value)
          elsif klass.respond_to?(:scoped)
            klass.scoped(:conditions => {foreign_key => primary_key_value})
          else
            klass.where(foreign_key => primary_key_value)
          end
        end
      end

      def has_one(association_id, options = {})
        define_method(association_id) do
          options = {
            :class_name => association_id.to_s.classify,
            :foreign_key => self.class.to_s.foreign_key,
            :primary_key => self.class.primary_key
          }.merge(options)

          scope = options[:class_name].safe_constantize

          if scope.respond_to?(:scoped) && options[:conditions]
            scope = scope.scoped(:conditions => options[:conditions])
          end
          scope.send("find_by_#{options[:foreign_key]}", send(options[:primary_key]))
        end
      end

      def belongs_to(association_id, options = {})
        options = {
          :class_name => association_id.to_s.classify,
          :foreign_key => association_id.to_s.foreign_key,
          :primary_key => "id"
        }.merge(options)

        field options[:foreign_key].to_sym
        belongs_to_options[association_id.to_s] = options

        define_method(association_id) do
          options[:class_name].safe_constantize.send("find_by_#{options[:primary_key]}", send(options[:foreign_key]))
        end

        define_method("#{association_id}=") do |new_value|
          attributes[options[:foreign_key].to_sym] = new_value ? new_value.send(options[:primary_key]) : nil
        end
      end

      private

      def has_many_through(association_id, options)
        source = (options[:source] || association_id).to_s

        define_method(association_id) do
          join_models = send(options[:through])
          join_model_class = join_models.klass
          raise ArgumentError, "has_many :through supports only ActiveHash join models" unless join_model_class.respond_to?(:has_many_options, true)

          if (belongs_to = join_model_class.send(:belongs_to_options)[source.singularize])
            klass = (options[:class_name] || belongs_to[:class_name]).safe_constantize
            klass.where(belongs_to[:primary_key].to_sym => join_models.map { |jm| jm.send(belongs_to[:foreign_key]) })
          elsif (has_many = join_model_class.send(:has_many_options)[source])
            klass = (options[:class_name] || has_many[:class_name] || source.classify).safe_constantize
            foreign_key = (has_many[:foreign_key] || join_model_class.to_s.foreign_key).to_sym
            primary_key = has_many[:primary_key] || join_model_class.primary_key
            klass.where(foreign_key => join_models.map { |jm| jm.send(primary_key) })
          else
            raise ArgumentError, "Could not find the source association :#{source} on #{join_model_class}"
          end
        end
      end

      def has_many_options
        @has_many_options ||= {}
      end

      def belongs_to_options
        @belongs_to_options ||= {}
      end
    end

  end
end
